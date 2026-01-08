import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app_config.dart';
import '../../../models/appointment_detail.dart';
import '../../../services/appointment_service.dart';
import '../../../widgets/attachment_list.dart';
import '../../../utils/initials.dart';
import '../medical_records/patient_medical_records_screen.dart';
import '../medical_records/create_medical_record_dialog.dart';
import '../medical_records/medical_record_detail_screen.dart';
import '../post_consultation/post_consultation_form_screen.dart';
import '../../../services/medical_record_service.dart';
import '../../../models/appointment.dart';
import '../../../models/doctor.dart';

class DoctorAppointmentDetailScreen extends StatefulWidget {
  final int appointmentId;
  const DoctorAppointmentDetailScreen({super.key, required this.appointmentId});

  @override
  State<DoctorAppointmentDetailScreen> createState() => _DoctorAppointmentDetailScreenState();
}

class _DoctorAppointmentDetailScreenState extends State<DoctorAppointmentDetailScreen> {
  AppointmentDetail? _detail;
  bool _loading = true;
  bool _isRescheduling = false;
  final _commentCtrl = TextEditingController();
  String _apiBase = '';
  MedicalRecord? _existingRecord;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _requestRescheduleAsDoctor() async {
    if (_isRescheduling) return;
    final appointmentTime = _detail?.appointmentTime;
    if (appointmentTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Lịch hẹn không có thời gian', isError: true),
      );
      return;
    }

    final now = DateTime.now();
    final minutesUntil = appointmentTime.difference(now).inMinutes;
    final hoursUntil = appointmentTime.difference(now).inHours;
    if (hoursUntil < 2 && minutesUntil > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Không thể đổi lịch trong vòng 2 giờ trước giờ khám', isError: true),
      );
      return;
    }

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: appointmentTime.isAfter(now) ? appointmentTime : now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
      helpText: 'Chọn ngày mới',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0EA5E9),
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedDate == null) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(appointmentTime),
      helpText: 'Chọn giờ mới',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0EA5E9),
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedTime == null) return;

    final newDateTime = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );

    if (newDateTime.isBefore(now)) {
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Không thể đổi lịch về thời gian trong quá khứ', isError: true),
      );
      return;
    }

    final hoursUntilNew = newDateTime.difference(now).inHours;
    if (hoursUntilNew < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Thời gian mới phải cách ít nhất 1 giờ so với hiện tại', isError: true),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.schedule_rounded, color: Color(0xFF0EA5E9), size: 24),
            SizedBox(width: 8),
            Expanded(child: Text('Xác nhận đổi lịch', style: TextStyle(fontWeight: FontWeight.bold))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Bạn muốn gửi đề xuất dời lịch cho bệnh nhân?', style: TextStyle(height: 1.5)),
            const SizedBox(height: 12),
            Text(
              'Thời gian hiện tại: ${_formatDateTimeShort(appointmentTime)}',
              style: const TextStyle(color: Colors.black87),
            ),
            Text(
              'Thời gian mới: ${_formatDateTimeShort(newDateTime)}',
              style: const TextStyle(color: Colors.black87),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.grey.shade300,
              foregroundColor: Colors.black87,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0EA5E9),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Gửi đề xuất'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isRescheduling = true);
    try {
      await AppointmentService().requestReschedule(
        appointmentId: widget.appointmentId,
        newTime: newDateTime,
        actor: 'doctor',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Đã gửi đề xuất dời lịch cho bệnh nhân'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        _buildSnackBar('Gửi đề xuất thất bại: $e', isError: true),
      );
    } finally {
      if (mounted) setState(() => _isRescheduling = false);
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

  String _formatDateTimeShort(DateTime dt) {
    final local = dt.toLocal();
    final date = DateFormat('dd/MM/yyyy', 'vi').format(local);
    final time = DateFormat('HH:mm').format(local);
    return '$date $time';
  }

  Widget _buildDoctorActionButtons() {
    final isEnabled = _canModifyAppointment && !_isRescheduling;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: isEnabled ? _requestRescheduleAsDoctor : null,
                icon: const Icon(Icons.schedule_rounded),
                label: const Text('Đổi lịch'),
              ),
            ),
          ],
        ),
        if (!isEnabled)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _canModifyAppointment
                  ? 'Đang gửi đề xuất dời lịch...'
                  : 'Chỉ có thể đổi lịch khi trạng thái là PENDING hoặc CONFIRMED.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Future<void> _bootstrap() async {
    _apiBase = await AppConfig.apiBase();
    if (!mounted) return;
    setState(() {});
    await _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await AppointmentService().getDetail(widget.appointmentId);
      if (!mounted) return;
      setState(() => _detail = d);
      
      // Nếu lịch đã hoàn thành, kiểm tra xem đã có hồ sơ chưa
      if (d?.status == 'COMPLETED' && d?.patient?.id != null) {
        try {
          final recordService = MedicalRecordService();
          final records = await recordService.getPatientRecords(
            patientId: d!.patient!.id,
            page: 1,
            limit: 100,
          );
          // Ưu tiên tìm hồ sơ của lịch này
          try {
            final record = records.records.firstWhere(
              (r) => r.appointmentId == widget.appointmentId,
            );
            if (mounted) {
              setState(() => _existingRecord = record);
            }
          } catch (_) {
            // Nếu chưa có hồ sơ cho appointment này, tìm hồ sơ gần đây nhất của bệnh nhân
            if (records.records.isNotEmpty) {
              final latestRecord = records.records.first; // Đã được sắp xếp theo visitDate DESC
              if (mounted) {
                setState(() => _existingRecord = latestRecord);
              }
            }
          }
        } catch (_) {
          // Chưa có hồ sơ - không sao
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tải chi tiết thất bại: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canModifyAppointment {
    final status = _detail?.status;
    return status == 'PENDING' || status == 'CONFIRMED';
  }
  
  Future<void> _showCreateRecordDialog() async {
    if (_detail == null) return;
    
    // Convert AppointmentDetail sang Appointment để dùng với PostConsultationFormScreen
    final appointment = _convertToAppointment(_detail!);
    
    final result = await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PostConsultationFormScreen(
          appointment: appointment,
          autoCompleteAppointment: false, // Trong trang chi tiết, chỉ tạo hồ sơ, không complete appointment
          patientName: _detail?.patient?.name, // Truyền tên bệnh nhân từ appointment detail
        ),
        fullscreenDialog: true,
      ),
    );
    
    if (result == true) {
      // Reload để cập nhật thông tin
      await _load();
    }
  }

  /// Convert AppointmentDetail sang Appointment
  Appointment _convertToAppointment(AppointmentDetail detail) {
    // Tạo Doctor object giả (vì AppointmentDetail không có doctor info)
    // Nhưng PostConsultationFormScreen không dùng doctor info, chỉ cần id, patientId, reason, symptoms
    final doctor = Doctor(
      id: '0', // Không dùng đến
      name: 'Bác sĩ',
      specialty: '', // Required, không nullable
      fee: 0, // Required
      account: '', // Required
    );

    return Appointment(
      id: detail.id.toString(),
      doctor: doctor,
      time: detail.appointmentTime,
      patientId: detail.patient?.id.toString(),
      patientNote: detail.note ?? '',
      amount: detail.amount,
      status: detail.status,
      paymentStatus: 'UNPAID', // Default, không có trong AppointmentDetail
      reason: detail.reason,
      symptoms: detail.symptoms,
      attachments: detail.attachments.isNotEmpty ? detail.attachments : null,
    );
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    try {
      await AppointmentService().approve(
        id: widget.appointmentId,
        doctorComment: _commentCtrl.text.trim().isEmpty ? null : _commentCtrl.text.trim(),
      );
      if (!mounted) return;
      
      // Đóng màn hình ngay lập tức, màn hình pending sẽ tự reload
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Approve thất bại: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  Future<void> _reject() async {
    final reason = await _askRejectReason(context);
    if (reason == null || reason.trim().isEmpty) return;
    try {
      await AppointmentService().reject(id: widget.appointmentId, rejectReason: reason.trim());
      if (!mounted) return;
      
      // Đóng màn hình ngay lập tức, màn hình pending sẽ tự reload
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reject thất bại: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  String _fmtDateTime(DateTime dt) {
    final local = dt.toLocal();
    final date = DateFormat('EEE, dd/MM/yyyy', 'vi').format(local);
    final time = DateFormat('HH:mm').format(local);
    return '$time • $date';
  }

  String? _buildAvatarUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http')) return raw;
    return '$_apiBase${raw.startsWith('/') ? raw : '/$raw'}';
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final patient = d?.patient;
    final rawAvatar = patient?.avatarUrl;
    final avatarUrl = _buildAvatarUrl(rawAvatar);

    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      extendBodyBehindAppBar: false,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: cs.surface,
        centerTitle: true,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.9),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Chi tiết yêu cầu khám',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (d == null)
              ? const Center(child: Text('Không tìm thấy dữ liệu'))
              : Stack(
                  children: [
                    // Content
                    ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                      children: [
                        _HeaderCard(
                          name: patient?.name ?? 'Bệnh nhân',
                          gender: patient?.gender,
                          phone: patient?.phone,
                          subtitle: d != null ? _fmtDateTime(d.appointmentTime) : '',
                          avatarUrl: avatarUrl,
                          onViewRecords: patient?.id != null ? () {
                            // ignore: avoid_print
                            print('[DoctorAppointmentDetail] Xem hồ sơ button pressed');
                            // ignore: avoid_print
                            print('[DoctorAppointmentDetail] _existingRecord: $_existingRecord');
                            
                            // Nếu đã có hồ sơ của lịch hẹn này, mở chi tiết hồ sơ
                            if (_existingRecord != null) {
                              // ignore: avoid_print
                              print('[DoctorAppointmentDetail] Opening MedicalRecordDetailScreen with recordId: ${_existingRecord!.id}');
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => MedicalRecordDetailScreen(
                                    recordId: _existingRecord!.id,
                                  ),
                                ),
                              );
                            } else {
                              // Chưa có hồ sơ của lịch này, mở danh sách hồ sơ của bệnh nhân
                              // ignore: avoid_print
                              print('[DoctorAppointmentDetail] Opening PatientMedicalRecordsScreen for patientId: ${patient!.id}');
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => PatientMedicalRecordsScreen(
                                    patientId: patient.id,
                                    patientName: patient.name,
                                  ),
                                ),
                              );
                            }
                          } : null,
                        ),
                        const SizedBox(height: 20),

                        _Section(
                          title: 'Thông tin cuộc hẹn',
                          icon: Icons.calendar_today_rounded,
                          children: [
                            _InfoTile(
                              icon: Icons.access_time_rounded,
                              iconColor: const Color(0xFF0EA5E9),
                              label: 'Thời gian hẹn',
                              value: d != null ? _fmtDateTime(d.appointmentTime) : '',
                            ),
                            if (d?.reason != null && d!.reason!.isNotEmpty)
                              _InfoTile(
                                icon: Icons.medical_information_rounded,
                                iconColor: const Color(0xFF8B5CF6),
                                label: 'Lý do khám',
                                value: d.reason!,
                              ),
                            if (d?.symptoms != null && d!.symptoms!.isNotEmpty)
                              _InfoTile(
                                icon: Icons.sick_rounded,
                                iconColor: const Color(0xFFF59E0B),
                                label: 'Triệu chứng',
                                value: d.symptoms!,
                              ),
                            if (d?.note != null && d!.note!.isNotEmpty)
                              _InfoTile(
                                icon: Icons.note_rounded,
                                iconColor: const Color(0xFF64748B),
                                label: 'Ghi chú của bệnh nhân',
                                value: d.note!,
                              ),
                            if (d?.status == 'CANCELLED' && (d?.cancelReason != null && d!.cancelReason!.isNotEmpty))
                              _InfoTile(
                                icon: Icons.cancel_rounded,
                                iconColor: const Color(0xFFEF4444),
                                label: 'Lý do hủy lịch',
                                value: d!.cancelReason!,
                              ),
                          ],
                        ),
                        if (_canModifyAppointment) ...[
                          const SizedBox(height: 20),
                          _buildDoctorActionButtons(),
                        ],

                        if (d?.attachments != null && d!.attachments.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          _Section(
                            title: 'Tệp đính kèm',
                            icon: Icons.attach_file_rounded,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF0EA5E9).withOpacity(0.04),
                                      blurRadius: 20,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                padding: const EdgeInsets.all(12),
                                child: AttachmentList(items: d.attachments),
                              ),
                            ],
                          ),
                        ],

                        // Hồ sơ khám bệnh (chỉ hiển thị khi đã hoàn thành)
                        if (d?.status == 'COMPLETED') ...[
                          const SizedBox(height: 20),
                          _Section(
                            title: 'Hồ sơ khám bệnh',
                            icon: Icons.medical_information_rounded,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF0EA5E9).withOpacity(0.04),
                                      blurRadius: 20,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    if (_existingRecord != null) ...[
                                      _InfoTile(
                                        icon: Icons.check_circle_rounded,
                                        iconColor: const Color(0xFF10B981),
                                        label: 'Trạng thái',
                                        value: 'Đã có hồ sơ',
                                      ),
                                      if (_existingRecord!.diagnosis != null && _existingRecord!.diagnosis!.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        _InfoTile(
                                          icon: Icons.medical_services_rounded,
                                          iconColor: const Color(0xFF8B5CF6),
                                          label: 'Chẩn đoán',
                                          value: _existingRecord!.diagnosis!,
                                        ),
                                      ],
                                    ] else ...[
                                      _InfoTile(
                                        icon: Icons.info_outline_rounded,
                                        iconColor: const Color(0xFFF59E0B),
                                        label: 'Trạng thái',
                                        value: 'Chưa có hồ sơ',
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        onPressed: _showCreateRecordDialog,
                                        icon: Icon(_existingRecord != null 
                                          ? Icons.edit_rounded 
                                          : Icons.add_rounded),
                                        label: Text(_existingRecord != null 
                                          ? 'Cập nhật hồ sơ' 
                                          : 'Tạo hồ sơ khám bệnh'),
                                        style: ElevatedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(vertical: 14),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 20),
                        if (d?.status == 'PENDING')
                          _Section(
                            title: 'Ghi chú của bác sĩ',
                            icon: Icons.edit_note_rounded,
                            children: [
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF0EA5E9).withOpacity(0.04),
                                      blurRadius: 20,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _commentCtrl,
                                  maxLines: 4,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Ví dụ: Đồng ý khám online, vui lòng chuẩn bị thiết bị và mạng ổn định...',
                                    hintStyle: TextStyle(
                                      color: const Color(0xFF94A3B8).withOpacity(0.8),
                                      fontSize: 14,
                                    ),
                                    prefixIcon: Container(
                                      margin: const EdgeInsets.all(12),
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0EA5E9).withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.note_alt_rounded,
                                        color: Color(0xFF0EA5E9),
                                        size: 20,
                                      ),
                                    ),
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.all(16),
                                  ),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),

                    // Action bar - chỉ hiển thị khi status là PENDING
                    if (d?.status == 'PENDING')
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 20,
                                offset: const Offset(0, -4),
                              ),
                            ],
                          ),
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFFEF4444).withOpacity(0.3),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: _reject,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 16),
                                        child: const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.cancel_rounded, color: Color(0xFFEF4444), size: 20),
                                            SizedBox(width: 8),
                                            Text(
                                              'Từ chối',
                                              style: TextStyle(
                                                color: Color(0xFFEF4444),
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF10B981), Color(0xFF059669)],
                                      begin: Alignment.centerLeft,
                                      end: Alignment.centerRight,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF10B981).withOpacity(0.4),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: _approve,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 16),
                                        child: const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                                            SizedBox(width: 8),
                                            Text(
                                              'Phê duyệt',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

Future<String?> _askRejectReason(BuildContext context) async {
  final ctrl = TextEditingController();
  final val = await showDialog<String>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.cancel_rounded,
                    color: Color(0xFFEF4444),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Lý do từ chối',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: ctrl,
                maxLines: 4,
                autofocus: true,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Vui lòng cho bệnh nhân biết lý do từ chối...',
                  hintStyle: TextStyle(color: const Color(0xFF94A3B8).withOpacity(0.8)),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    child: const Text(
                      'Hủy',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEF4444).withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => Navigator.pop(ctx, ctrl.text),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          alignment: Alignment.center,
                          child: const Text(
                            'Gửi',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return val;
}

// ======================= UI Components =======================

class _HeaderCard extends StatelessWidget {
  final String name;
  final String? gender;
  final String? phone;
  final String subtitle;
  final String? avatarUrl;
  final VoidCallback? onViewRecords;

  const _HeaderCard({
    required this.name,
    required this.subtitle,
    this.gender,
    this.phone,
    this.avatarUrl,
    this.onViewRecords,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withOpacity(0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Stack(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: (avatarUrl?.isNotEmpty == true)
                    ? ClipOval(
                        child: Image.network(
                          avatarUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              safeInitials(name, max: 2),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                fontSize: 22,
                              ),
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          safeInitials(name, max: 2),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            fontSize: 22,
                          ),
                        ),
                      ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFE2E8F0), width: 2),
                  ),
                  child: const Icon(
                    Icons.videocam_rounded,
                    size: 16,
                    color: Color(0xFF0EA5E9),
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
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (gender?.isNotEmpty == true)
                      _ChipTag(text: gender!, icon: Icons.person_outline),
                    if (phone?.isNotEmpty == true)
                      _ChipTag(text: phone!, icon: Icons.phone_outlined),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0EA5E9).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: Color(0xFF0EA5E9),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        subtitle,
                        style: const TextStyle(
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (onViewRecords != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onViewRecords,
                      icon: const Icon(Icons.medical_information_rounded, size: 18),
                      label: const Text('Xem hồ sơ khám bệnh'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _Section({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: const Color(0xFF0EA5E9)),
            ),
            const SizedBox(width: 10),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        ...children,
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _InfoTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: Color(0xFF0F172A),
                    height: 1.5,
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

class _ChipTag extends StatelessWidget {
  final String text;
  final IconData icon;

  const _ChipTag({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0EA5E9).withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFF0EA5E9).withOpacity(0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF0EA5E9)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              color: Color(0xFF0EA5E9),
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

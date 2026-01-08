import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../services/medical_record_service.dart';
import '../../../services/appointment_service.dart';
import '../../../services/notification_service.dart';
import '../../../models/appointment.dart';
import '../../../features/reschedule/doctor_reschedule_proposal_dialog.dart';

class PrescriptionItem {
  String name;
  String dosage;
  String frequency;
  String duration;
  String note;

  PrescriptionItem({
    this.name = '',
    this.dosage = '',
    this.frequency = '',
    this.duration = '',
    this.note = '',
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'dosage': dosage,
      'frequency': frequency,
      'duration': duration,
      'note': note,
    };
  }
}

class PostConsultationFormScreen extends StatefulWidget {
  final Appointment appointment;
  final bool autoCompleteAppointment; // Nếu true: tự động complete appointment sau khi lưu
  final String? patientName; // Tên bệnh nhân (optional, nếu không có sẽ hiện ID)

  const PostConsultationFormScreen({
    Key? key,
    required this.appointment,
    this.autoCompleteAppointment = true, // Mặc định true cho flow "Hoàn thành"
    this.patientName,
  }) : super(key: key);

  @override
  State<PostConsultationFormScreen> createState() => _PostConsultationFormScreenState();
}

class _PostConsultationFormScreenState extends State<PostConsultationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  // Form fields
  final TextEditingController _diagnosisController = TextEditingController();
  final TextEditingController _icd10Controller = TextEditingController();
  final TextEditingController _treatmentController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  
  DateTime? _followUpDate;
  List<PrescriptionItem> _prescriptions = [PrescriptionItem()];

  @override
  void dispose() {
    _diagnosisController.dispose();
    _icd10Controller.dispose();
    _treatmentController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      final appointmentId = int.tryParse(widget.appointment.id) ?? 0;
      if (appointmentId <= 0) {
        throw Exception('ID lịch hẹn không hợp lệ');
      }

      // Lọc prescriptions có tên thuốc (không rỗng)
      final validPrescriptions = _prescriptions
          .where((p) => p.name.trim().isNotEmpty)
          .map((p) => p.toJson())
          .toList();

      // Tạo Medical Record (nếu có thông tin)
      final hasData = _diagnosisController.text.trim().isNotEmpty ||
          _treatmentController.text.trim().isNotEmpty ||
          validPrescriptions.isNotEmpty ||
          _notesController.text.trim().isNotEmpty;

      if (hasData) {
        await MedicalRecordService().createMedicalRecord(
          appointmentId: appointmentId,
          diagnosis: _diagnosisController.text.trim().isEmpty 
              ? null 
              : _diagnosisController.text.trim(),
          icd10Code: _icd10Controller.text.trim().isEmpty 
              ? null 
              : _icd10Controller.text.trim(),
          treatment: _treatmentController.text.trim().isEmpty 
              ? null 
              : _treatmentController.text.trim(),
          prescription: validPrescriptions.isEmpty ? null : validPrescriptions,
          notes: _notesController.text.trim().isEmpty 
              ? null 
              : _notesController.text.trim(),
          followUpDate: _followUpDate?.toIso8601String(),
        );
      }

      // Complete appointment (chỉ khi autoCompleteAppointment = true)
      if (widget.autoCompleteAppointment) {
        await AppointmentService().completeAppointment(
          id: appointmentId,
          realEndTime: DateTime.now(),
        );

        if (!mounted) return;

        // Kiểm tra và hiển thị reschedule proposal dialog
        await _checkRescheduleNotification(context);
      }

      if (!mounted) return;

      // Đóng form
      Navigator.of(context).pop(true);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.autoCompleteAppointment
                ? (hasData 
                    ? 'Đã lưu hồ sơ và hoàn thành ca khám' 
                    : 'Đã hoàn thành ca khám')
                : (hasData 
                    ? 'Đã lưu hồ sơ thành công' 
                    : 'Chưa có thông tin để lưu'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: ${e.toString()}')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleSkip() async {
    if (_isLoading) return;

    // Hỏi xác nhận
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ qua hồ sơ?'),
        content: const Text(
          'Bạn có chắc muốn bỏ qua việc ghi hồ sơ? Bạn có thể ghi sau.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Bỏ qua'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);

    try {
      final appointmentId = int.tryParse(widget.appointment.id) ?? 0;
      if (appointmentId <= 0) {
        throw Exception('ID lịch hẹn không hợp lệ');
      }

      // Complete appointment (chỉ khi autoCompleteAppointment = true)
      if (widget.autoCompleteAppointment) {
        await AppointmentService().completeAppointment(
          id: appointmentId,
          realEndTime: DateTime.now(),
        );

        if (!mounted) return;

        // Kiểm tra và hiển thị reschedule proposal dialog
        await _checkRescheduleNotification(context);
      }

      if (!mounted) return;

      // Đóng form
      Navigator.of(context).pop(true);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.autoCompleteAppointment
                ? 'Đã hoàn thành ca khám'
                : 'Đã bỏ qua ghi hồ sơ',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: ${e.toString()}')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _checkRescheduleNotification(BuildContext context) async {
    try {
      // Đợi một chút để backend kịp lưu notification vào DB
      await Future.delayed(const Duration(milliseconds: 1500));
      
      if (!mounted) return;
      
      final notificationService = NotificationService();
      final response = await notificationService.getNotifications(limit: 5, offset: 0);
      
      // Tìm notification reschedule_proposal chưa đọc
      try {
        final rescheduleNotif = response.notifications.firstWhere(
          (n) => n.type == 'reschedule_proposal' && !n.isRead,
        );
        
        if (rescheduleNotif.data != null && mounted) {
          // Hiển thị dialog
          showDialog(
            context: context,
            barrierDismissible: true,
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
      }
    } catch (e) {
      // Lỗi khi check notification - không cần làm gì
    }
  }

  void _addPrescription() {
    setState(() {
      _prescriptions.add(PrescriptionItem());
    });
  }

  void _removePrescription(int index) {
    setState(() {
      _prescriptions.removeAt(index);
    });
  }

  Future<void> _selectFollowUpDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      locale: const Locale('vi', 'VN'),
    );

    if (picked != null) {
      setState(() {
        _followUpDate = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ bệnh án'),
        actions: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Thông tin bệnh nhân
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thông tin bệnh nhân',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Bệnh nhân: ${widget.patientName ?? (widget.appointment.patientId != null ? "ID ${widget.appointment.patientId}" : "N/A")}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (widget.appointment.reason != null) ...[
                      const SizedBox(height: 4),
                      Text('Lý do khám: ${widget.appointment.reason}'),
                    ],
                    if (widget.appointment.symptoms != null) ...[
                      const SizedBox(height: 4),
                      Text('Triệu chứng: ${widget.appointment.symptoms}'),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Chẩn đoán
            TextFormField(
              controller: _diagnosisController,
              decoration: const InputDecoration(
                labelText: 'Chẩn đoán *',
                hintText: 'Nhập chẩn đoán',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.medical_services),
              ),
              maxLines: 2,
            ),

            const SizedBox(height: 16),

            // Mã ICD-10
            TextFormField(
              controller: _icd10Controller,
              decoration: InputDecoration(
                labelText: 'Mã ICD-10',
                hintText: 'Ví dụ: J00, K59.0',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.code),
                helperText: 'Mã phân loại bệnh quốc tế (ICD-10). Ví dụ: J00 (Cảm lạnh), K59.0 (Táo bón)',
                helperMaxLines: 2,
              ),
            ),

            const SizedBox(height: 16),

            // Điều trị
            TextFormField(
              controller: _treatmentController,
              decoration: const InputDecoration(
                labelText: 'Điều trị',
                hintText: 'Mô tả phương pháp điều trị',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.healing),
              ),
              maxLines: 4,
            ),

            const SizedBox(height: 16),

            // Đơn thuốc
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Đơn thuốc',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: cs.primary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle),
                          onPressed: _addPrescription,
                          tooltip: 'Thêm thuốc',
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...List.generate(_prescriptions.length, (index) {
                      return _buildPrescriptionItem(index);
                    }),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Ghi chú
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                hintText: 'Ghi chú thêm về ca khám',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.note),
              ),
              maxLines: 4,
            ),

            const SizedBox(height: 16),

            // Lịch tái khám
            Card(
              child: InkWell(
                onTap: _selectFollowUpDate,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today, color: cs.primary),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Lịch tái khám',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _followUpDate != null
                                  ? DateFormat('dd/MM/yyyy', 'vi').format(_followUpDate!)
                                  : 'Chọn ngày tái khám (tùy chọn)',
                              style: TextStyle(
                                color: _followUpDate != null 
                                    ? cs.onSurface 
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_followUpDate != null)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            setState(() => _followUpDate = null);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isLoading ? null : _handleSkip,
                    child: const Text('Bỏ qua'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleSave,
                    child: const Text('Lưu và hoàn thành'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildPrescriptionItem(int index) {
    final item = _prescriptions[index];
    final cs = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Thuốc ${index + 1}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: cs.primary,
                  ),
                ),
                if (_prescriptions.length > 1)
                  IconButton(
                    icon: const Icon(Icons.delete, size: 20),
                    onPressed: () => _removePrescription(index),
                    color: Colors.red,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: item.name,
              decoration: const InputDecoration(
                labelText: 'Tên thuốc',
                hintText: 'Ví dụ: Paracetamol',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (value) => item.name = value,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: item.dosage,
                    decoration: const InputDecoration(
                      labelText: 'Liều lượng',
                      hintText: '500mg',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => item.dosage = value,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: item.frequency,
                    decoration: const InputDecoration(
                      labelText: 'Tần suất',
                      hintText: '2 lần/ngày',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => item.frequency = value,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: item.duration,
                    decoration: const InputDecoration(
                      labelText: 'Thời gian',
                      hintText: '7 ngày',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => item.duration = value,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: item.note,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú',
                      hintText: 'Sau ăn',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) => item.note = value,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


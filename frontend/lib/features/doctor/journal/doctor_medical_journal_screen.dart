import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../models/appointment.dart';
import '../../../models/user_profile.dart';
import '../../../services/appointment_service.dart';
import '../../../services/session_service.dart';
import '../appointments/doctor_appointment_detail_screen.dart';
import '../medical_records/medical_record_detail_screen.dart';
import '../../../services/medical_record_service.dart';

/// Màn hình Nhật ký khám bệnh của bác sĩ
/// 
/// Chức năng:
/// - Hiển thị tất cả các lịch khám đã hoàn thành (COMPLETED)
/// - Nhóm theo tháng/năm để dễ tìm kiếm
/// - Cho phép xem chi tiết từng lịch khám và hồ sơ khám bệnh tương ứng
/// - Hỗ trợ pull-to-refresh để cập nhật dữ liệu
class DoctorMedicalJournalScreen extends StatefulWidget {
  final UserProfile user;
  
  const DoctorMedicalJournalScreen({
    super.key,
    required this.user,
  });

  @override
  State<DoctorMedicalJournalScreen> createState() => _DoctorMedicalJournalScreenState();
}

class _DoctorMedicalJournalScreenState extends State<DoctorMedicalJournalScreen> {
  List<Appointment> _allAppointments = [];
  Map<String, List<Appointment>> _groupedByMonth = {};
  bool _loading = true;
  String? _error;

  // Lấy user từ SessionService để tự động cập nhật khi profile thay đổi
  UserProfile get _currentUser => SessionService.I.user ?? widget.user;
  int get _doctorId => int.tryParse(_currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAppointments());
  }

  /// Load danh sách appointments đã hoàn thành
  Future<void> _loadAppointments() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Lấy tất cả appointments của bác sĩ
      final list = await AppointmentService().listMine(
        role: 'doctor',
        userId: _doctorId,
      );

      // Lọc chỉ lấy các appointments đã hoàn thành
      final completed = list.where((a) => a.status == 'COMPLETED').toList();
      
      // Sắp xếp theo thời gian giảm dần (mới nhất trước)
      completed.sort((a, b) => b.time.compareTo(a.time));

      if (!mounted) return;

      setState(() {
        _allAppointments = completed;
        _groupedByMonth = _groupByMonth(completed);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// Nhóm appointments theo tháng/năm
  /// 
  /// Key format: "YYYY-MM" (ví dụ: "2025-11")
  /// Value: Danh sách appointments trong tháng đó
  Map<String, List<Appointment>> _groupByMonth(List<Appointment> appointments) {
    final Map<String, List<Appointment>> grouped = {};
    
    for (final appt in appointments) {
      final monthKey = DateFormat('yyyy-MM').format(appt.time);
      grouped.putIfAbsent(monthKey, () => []).add(appt);
    }
    
    return grouped;
  }

  /// Lấy tên tháng tiếng Việt
  String _getMonthName(String monthKey) {
    final date = DateTime.parse('$monthKey-01');
    return DateFormat('MMMM yyyy', 'vi').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Nhật ký khám bệnh',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              'Lịch sử các ca khám đã hoàn thành',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _loadAppointments,
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: _buildBody(cs),
    );
  }

  Widget _buildBody(ColorScheme cs) {
    if (_loading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 60,
              height: 60,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Đang tải nhật ký...',
              style: TextStyle(
                fontSize: 16,
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 64,
                color: cs.error,
              ),
              const SizedBox(height: 16),
              Text(
                'Lỗi tải dữ liệu',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _loadAppointments,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    if (_allAppointments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: cs.primaryContainer.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.medical_information_outlined,
                  size: 60,
                  color: cs.primary,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'Chưa có nhật ký khám bệnh',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Nhật ký sẽ xuất hiện ở đây\nsau khi bạn hoàn thành các ca khám',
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

    // Hiển thị danh sách nhóm theo tháng
    return RefreshIndicator(
      onRefresh: _loadAppointments,
      color: cs.primary,
      backgroundColor: cs.surface,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _groupedByMonth.length,
        itemBuilder: (context, index) {
          final monthKey = _groupedByMonth.keys.elementAt(index);
          final appointments = _groupedByMonth[monthKey]!;
          
          return _MonthSection(
            monthName: _getMonthName(monthKey),
            appointments: appointments,
            onAppointmentTap: _handleAppointmentTap,
          );
        },
      ),
    );
  }

  /// Xử lý khi tap vào một appointment
  Future<void> _handleAppointmentTap(Appointment appointment) async {
    // Kiểm tra xem có hồ sơ khám bệnh tương ứng không
    try {
      final recordService = MedicalRecordService();
      final patientIdStr = appointment.patientId;
      
      if (patientIdStr != null) {
        final patientId = int.tryParse(patientIdStr) ?? 0;
        if (patientId <= 0) {
          // Không có patientId hợp lệ, mở chi tiết lịch hẹn
          if (!mounted) return;
          final appointmentId = int.tryParse(appointment.id) ?? 0;
          if (appointmentId <= 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('ID lịch hẹn không hợp lệ')),
            );
            return;
          }
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DoctorAppointmentDetailScreen(
                appointmentId: appointmentId,
              ),
            ),
          );
          return;
        }
        
        final records = await recordService.getPatientRecords(
          patientId: patientId,
          page: 1,
          limit: 100,
        );
        
        final appointmentId = int.tryParse(appointment.id) ?? -1;
        if (appointmentId > 0) {
          try {
            final record = records.records.firstWhere(
              (r) => r.appointmentId == appointmentId,
            );
            
            // Có hồ sơ, hiển thị dialog để chọn xem chi tiết lịch hẹn hoặc hồ sơ
            if (!mounted) return;
            await _showAppointmentOptionsDialog(appointment, record);
            return;
          } catch (_) {
            // Không có hồ sơ
          }
        }
      }
    } catch (_) {
      // Lỗi khi tải hồ sơ, vẫn mở chi tiết lịch hẹn
    }
    
    // Mở chi tiết lịch hẹn
    if (!mounted) return;
    final appointmentId = int.tryParse(appointment.id) ?? 0;
    if (appointmentId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ID lịch hẹn không hợp lệ')),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DoctorAppointmentDetailScreen(
          appointmentId: appointmentId,
        ),
      ),
    );
  }

  /// Hiển thị dialog cho phép chọn xem chi tiết lịch hẹn hoặc hồ sơ khám bệnh
  Future<void> _showAppointmentOptionsDialog(
    Appointment appointment,
    dynamic record,
  ) async {
    final cs = Theme.of(context).colorScheme;
    
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.medical_information_rounded,
                color: cs.onPrimaryContainer,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Chọn xem',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.calendar_today_rounded, color: cs.primary),
              title: const Text('Chi tiết lịch hẹn'),
              subtitle: const Text('Xem thông tin cuộc hẹn'),
              onTap: () {
                Navigator.pop(context, 'appointment');
              },
            ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.medical_information_rounded, color: cs.primary),
              title: const Text('Hồ sơ khám bệnh'),
              subtitle: const Text('Xem hồ sơ đã ghi'),
              onTap: () {
                Navigator.pop(context, 'record');
              },
            ),
          ],
        ),
      ),
    ).then((value) async {
      if (!mounted) return;
      
      if (value == 'appointment') {
        final appointmentId = int.tryParse(appointment.id) ?? 0;
        if (appointmentId <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('ID lịch hẹn không hợp lệ')),
          );
          return;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DoctorAppointmentDetailScreen(
              appointmentId: appointmentId,
            ),
          ),
        );
      } else if (value == 'record') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MedicalRecordDetailScreen(
              recordId: record.id,
            ),
          ),
        );
      }
    });
  }
}

/// Widget hiển thị một section cho một tháng
class _MonthSection extends StatelessWidget {
  final String monthName;
  final List<Appointment> appointments;
  final Function(Appointment) onAppointmentTap;

  const _MonthSection({
    required this.monthName,
    required this.appointments,
    required this.onAppointmentTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header tháng
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      cs.primaryContainer,
                      cs.secondaryContainer,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: cs.onPrimaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      monthName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: cs.onPrimaryContainer,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: cs.surface.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${appointments.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Danh sách appointments trong tháng
        ...appointments.map((appt) => _JournalAppointmentCard(
          appointment: appt,
          onTap: () => onAppointmentTap(appt),
        )),
      ],
    );
  }
}

/// Widget hiển thị một appointment trong nhật ký
class _JournalAppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onTap;

  const _JournalAppointmentCard({
    required this.appointment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateFormat = DateFormat('dd/MM/yyyy');
    final timeFormat = DateFormat('HH:mm');
    
    final isPaid = appointment.paymentStatus == 'PAID';
    final appointmentTime = appointment.time;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: cs.outlineVariant.withOpacity(0.5),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // Icon và thời gian
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          cs.primaryContainer,
                          cs.secondaryContainer,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: cs.primary.withOpacity(0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          dateFormat.format(appointmentTime).split('/')[0],
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                        Text(
                          timeFormat.format(appointmentTime),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Thông tin
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                dateFormat.format(appointmentTime),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ),
                            // Badge thanh toán
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (isPaid ? Colors.green : Colors.orange)
                                    .withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: (isPaid ? Colors.green : Colors.orange)
                                      .withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isPaid
                                        ? Icons.check_circle_rounded
                                        : Icons.schedule_rounded,
                                    size: 12,
                                    color: isPaid
                                        ? Colors.green.shade700
                                        : Colors.orange.shade700,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    isPaid ? 'ĐÃ TT' : 'CHƯA TT',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: isPaid
                                          ? Colors.green.shade800
                                          : Colors.orange.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 14,
                              color: cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              timeFormat.format(appointmentTime),
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Icon mũi tên
                  Icon(
                    Icons.chevron_right_rounded,
                    color: cs.onSurfaceVariant,
                    size: 24,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


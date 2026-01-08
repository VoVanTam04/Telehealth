import 'dart:async';
import 'package:flutter/material.dart';

import '../../../models/user_profile.dart';
import '../../../models/appointment.dart';
import '../../../services/appointment_service.dart';
import './appointment_detail_screen.dart' as detail;
import '../../../services/realtime_service.dart';
import '../../../app_config.dart';
import '../history/patient_history_screen.dart';

class AppointmentsScreen extends StatefulWidget {
  final UserProfile user;
  const AppointmentsScreen({super.key, required this.user});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  final _items = <Appointment>[];
  String _filter = 'ALL';
  bool _loading = false;
  RealtimeService? _rt;

  int get _patientId => int.tryParse(widget.user.id) ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _fetchAppointments();
      await _initRealtime();
    });
  }

  Future<void> _fetchAppointments() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final list = await AppointmentService().listMine(
        role: 'patient',
        userId: _patientId,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(list);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không tải được lịch: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _initRealtime() async {
    try {
      final base = await AppConfig.socketBase();
      _rt = RealtimeService(baseUrl: base);
      _rt!.connect();
      _rt!.joinRooms(['user:$_patientId']);
      
      _rt!.onStatusUpdated((payload) {
        try {
          final id = (payload['id'] ?? '').toString();
          final status = (payload['status'] ?? '').toString();
          if (id.isEmpty || status.isEmpty) return;
          final i = _items.indexWhere((a) => a.id == id);
          if (i >= 0) {
            setState(() {
              _items[i] = _items[i].copyWith(status: status);
            });
          }
        } catch (_) {}
      });

      _rt!.onPaymentUpdated((payload) {
        try {
          final id = (payload['id'] ?? '').toString();
          final paymentStatus = (payload['paymentStatus'] ?? '').toString();
          final paymentRef = (payload['paymentRef']?.toString());
          if (id.isEmpty || paymentStatus.isEmpty) return;
          final i = _items.indexWhere((a) => a.id == id);
          if (i >= 0) {
            setState(() {
              _items[i] = _items[i].copyWith(
                paymentStatus: paymentStatus,
                paymentRef: paymentRef?.isEmpty == true ? null : paymentRef,
              );
            });
          }
        } catch (_) {}
      });

    } catch (_) {}
  }

  // Refresh danh sách khi quay lại từ chi tiết lịch hẹn
  // Được gọi từ onTap của appointment card

  @override
  void dispose() {
    _rt?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: const Text(
          'Lịch hẹn của tôi',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 8),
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
            child: IconButton(
              tooltip: 'Lịch sử khám',
              icon: const Icon(Icons.history_rounded, size: 20),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientHistoryScreen(user: widget.user),
                  ),
                );
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 12),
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
            child: IconButton(
              tooltip: 'Làm mới',
              icon: const Icon(Icons.refresh_rounded, size: 20),
              onPressed: _loading ? null : _fetchAppointments,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchAppointments,
        color: const Color(0xFF0EA5E9),
        child: Stack(
          children: [
            // Gradient header
            Container(
              height: 220,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF0EA5E9).withOpacity(0.08),
                    const Color(0xFF06B6D4).withOpacity(0.06),
                  ],
                ),
              ),
            ),
            // Decorative circle
            Positioned(
              top: -50,
              right: -50,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.1),
                ),
              ),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 120, 20, 24),
              children: [
                // Filter chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: 'Tất cả',
                        icon: Icons.apps_rounded,
                        isSelected: _filter == 'ALL',
                        onTap: () => setState(() => _filter = 'ALL'),
                      ),
                      const SizedBox(width: 10),
                      _FilterChip(
                        label: 'Sắp tới',
                        icon: Icons.upcoming_rounded,
                        isSelected: _filter == 'UPCOMING',
                        onTap: () => setState(() => _filter = 'UPCOMING'),
                      ),
                      const SizedBox(width: 10),
                      _FilterChip(
                        label: 'Chưa thanh toán',
                        icon: Icons.payment_rounded,
                        isSelected: _filter == 'UNPAID',
                        onTap: () => setState(() => _filter = 'UNPAID'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                
                if (list.isEmpty && !_loading)
                  _EmptyState(filter: _filter)
                else
                  ...list.map((a) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _AppointmentCard(
                          appointment: a,
                          onTap: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => detail.AppointmentDetailScreen(
                                  appt: a,
                                  userName: widget.user.name,
                                  userId: widget.user.id,
                                ),
                              ),
                            );
                            // Refresh khi quay lại để đảm bảo hiển thị thời gian mới nhất (sau khi reschedule)
                            // Refresh nếu có result hoặc sau một khoảng thời gian ngắn để đảm bảo backend đã cập nhật
                            if (result == true) {
                              await _fetchAppointments();
                            } else {
                              // Delay một chút để đảm bảo backend đã cập nhật xong (nếu có reschedule)
                              Future.delayed(const Duration(milliseconds: 500), () {
                                if (mounted) {
                                  _fetchAppointments();
                                }
                              });
                            }
                          },
                        ),
                      )),
              ],
            ),
            if (_loading)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withOpacity(0.1),
                  child: const Center(
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Appointment> _filtered() {
    final now = DateTime.now();
    return _items.where((a) {
      // Loại bỏ COMPLETED và CANCELLED khỏi danh sách lịch hẹn (chuyển sang lịch sử)
      if (a.status == 'COMPLETED' || a.status == 'CANCELLED') return false;
      
      switch (_filter) {
        case 'UPCOMING':
          return a.time.isAfter(now);
        case 'UNPAID':
          return a.paymentStatus != 'PAID';
        default:
          return true;
      }
    }).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }
}

// =================== FILTER CHIP ===================
class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                  )
                : null,
            color: isSelected ? null : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? const Color(0xFF0EA5E9) : const Color(0xFFE2E8F0),
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: isSelected ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =================== APPOINTMENT CARD ===================
class _AppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onTap;

  const _AppointmentCard({
    required this.appointment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final paid = appointment.paymentStatus == 'PAID';
    final statusConfig = _getStatusConfig(appointment.status);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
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
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            _getInitial(appointment.doctor.name),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFFE2E8F0), width: 2),
                          ),
                          child: const Icon(
                            Icons.medical_services_rounded,
                            size: 12,
                            color: Color(0xFF0EA5E9),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appointment.doctor.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          appointment.doctor.specialty,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 1,
                color: const Color(0xFFF1F5F9),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.calendar_month_rounded,
                      size: 16,
                      color: Color(0xFF0EA5E9),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _formatDateTime(appointment.time),
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: statusConfig.color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: statusConfig.color.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusConfig.icon, size: 14, color: statusConfig.color),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              statusConfig.label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: statusConfig.color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: (paid ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                            .withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (paid ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                              .withOpacity(0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            paid ? Icons.check_circle_rounded : Icons.payment_rounded,
                            size: 14,
                            color: paid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              paid ? 'Đã thanh toán' : 'Chưa thanh toán',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: paid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                              ),
                            ),
                          ),
                        ],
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
  }

  String _getInitial(String name) {
    final t = name.trim();
    if (t.isEmpty) return '?';
    return t[0].toUpperCase();
  }

  String _formatDateTime(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year} • '
        '${dt.hour.toString().padLeft(2, '0')}:'
        '${dt.minute.toString().padLeft(2, '0')}';
  }

  _StatusConfig _getStatusConfig(String status) {
    switch (status) {
      case 'CONFIRMED':
        return _StatusConfig(
          label: 'Đã xác nhận',
          color: const Color(0xFF10B981),
          icon: Icons.check_circle_rounded,
        );
      case 'PENDING':
        return _StatusConfig(
          label: 'Chờ xác nhận',
          color: const Color(0xFFF59E0B),
          icon: Icons.schedule_rounded,
        );
      case 'CANCELLED':
        return _StatusConfig(
          label: 'Đã hủy',
          color: const Color(0xFFEF4444),
          icon: Icons.cancel_rounded,
        );
      default:
        return _StatusConfig(
          label: status,
          color: const Color(0xFF64748B),
          icon: Icons.info_outline_rounded,
        );
    }
  }
}

class _StatusConfig {
  final String label;
  final Color color;
  final IconData icon;

  _StatusConfig({
    required this.label,
    required this.color,
    required this.icon,
  });
}

// =================== EMPTY STATE ===================
class _EmptyState extends StatelessWidget {
  final String filter;

  const _EmptyState({required this.filter});

  @override
  Widget build(BuildContext context) {
    String message;
    IconData icon;

    switch (filter) {
      case 'UPCOMING':
        message = 'Chưa có lịch hẹn sắp tới';
        icon = Icons.upcoming_rounded;
        break;
      case 'UNPAID':
        message = 'Không có lịch hẹn chưa thanh toán';
        icon = Icons.payment_rounded;
        break;
      case 'COMPLETED':
        message = 'Chưa có lịch hẹn hoàn thành';
        icon = Icons.done_all_rounded;
        break;
      default:
        message = 'Chưa có lịch hẹn nào';
        icon = Icons.event_busy_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF0EA5E9).withOpacity(0.1),
                  const Color(0xFF06B6D4).withOpacity(0.05),
                ],
              ),
            ),
            child: Icon(
              icon,
              size: 64,
              color: const Color(0xFF0EA5E9).withOpacity(0.6),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF0F172A),
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Các lịch hẹn của bạn sẽ xuất hiện ở đây',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: const Color(0xFF64748B),
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

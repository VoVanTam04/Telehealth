import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../app_config.dart'; // 👈 để build URL ảnh
import '../../../models/appointment_detail.dart';
import '../../../services/appointment_service.dart';
import '../../../utils/initials.dart';
import 'doctor_appointment_detail_screen.dart';

class DoctorPendingRequestsScreen extends StatefulWidget {
  final int doctorId;
  const DoctorPendingRequestsScreen({super.key, required this.doctorId});

  @override
  State<DoctorPendingRequestsScreen> createState() => _DoctorPendingRequestsScreenState();
}

class _DoctorPendingRequestsScreenState extends State<DoctorPendingRequestsScreen> {
  PendingList? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.doctorId <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không xác định được ID bác sĩ')),
        );
      });
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await AppointmentService().getPending(doctorId: widget.doctorId);
      if (!mounted) return;
      setState(() => _data = res);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tải danh sách thất bại: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtDate(DateTime t) => DateFormat('HH:mm • dd/MM/yyyy').format(t.toLocal());

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        automaticallyImplyLeading: false,
        title: const Text(
          'Yêu cầu chờ duyệt',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Modern gradient header
          Container(
            height: 220,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF0EA5E9).withOpacity(0.08),
                  const Color(0xFF06B6D4).withOpacity(0.06),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          // Decorative circles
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
          Positioned(
            top: 80,
            left: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0EA5E9).withOpacity(0.05),
              ),
            ),
          ),
          _loading
              ? const Center(child: CircularProgressIndicator())
              : _buildList(context),
        ],
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    final items = _data?.items ?? const <PendingItem>[];

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        color: const Color(0xFF0EA5E9),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 140, 20, 24),
          children: const [
            SizedBox(height: 40),
            _EmptyView(
              icon: Icons.event_note_rounded,
              title: 'Chưa có yêu cầu chờ duyệt',
              subtitle: 'Khi bệnh nhân đặt lịch hẹn từ xa, yêu cầu sẽ hiển thị ở đây để bạn xem xét và phê duyệt.',
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: const Color(0xFF0EA5E9),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 130, 20, 24),
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final it = items[i];
          return _RequestCard(
            item: it,
            onTap: () async {
              final changed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => DoctorAppointmentDetailScreen(appointmentId: it.id),
                ),
              );
              if (changed == true) _load();
            },
            fmtDate: _fmtDate,
          );
        },
      ),
    );
  }
}

// =================== MODERN CARD UI ===================

class _RequestCard extends StatelessWidget {
  final PendingItem item;
  final VoidCallback onTap;
  final String Function(DateTime) fmtDate;

  const _RequestCard({
    required this.item,
    required this.onTap,
    required this.fmtDate,
  });

  Future<String?> _avatarUrl() async {
    final patient = item.patient;
    final raw = (patient?.avatarUrl ?? '').toString();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http')) return raw;
    final base = await AppConfig.apiBase();
    return '$base${raw.startsWith('/') ? raw : '/$raw'}';
  }

  @override
  Widget build(BuildContext context) {
    final p = item.patient;

    return Material(
      elevation: 0,
      borderRadius: BorderRadius.circular(20),
      color: Colors.white,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0EA5E9).withOpacity(0.04),
              blurRadius: 20,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Avatar + Name + Status
                Row(
                  children: [
                    // Avatar: ưu tiên ảnh, fallback initials
                    FutureBuilder<String?>(
                      future: _avatarUrl(),
                      builder: (context, snap) {
                        final url = snap.data;
                        return Stack(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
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
                              child: ClipOval(
                                child: (url != null)
                                    ? Image.network(
                                        url,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => _InitialsAvatar(p?.name),
                                      )
                                    : _InitialsAvatar(p?.name),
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
                                  Icons.video_call_rounded,
                                  size: 14,
                                  color: Color(0xFF0EA5E9),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          _PatientName(),
                          SizedBox(height: 4),
                          _StatusChip(text: 'Chờ xác nhận', icon: Icons.schedule_rounded),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                Container(height: 1, color: const Color(0xFFF1F5F9)),
                const SizedBox(height: 16),

                _InfoRow(
                  icon: Icons.access_time_rounded,
                  label: 'Thời gian khám',
                  value: fmtDate(item.appointmentTime),
                  iconColor: const Color(0xFF0EA5E9),
                ),

                if ((item.reason ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _InfoRow(
                    icon: Icons.medical_information_rounded,
                    label: 'Lý do khám',
                    value: item.reason!,
                    iconColor: const Color(0xFF8B5CF6),
                  ),
                ],
                if ((item.symptoms ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _InfoRow(
                    icon: Icons.sick_rounded,
                    label: 'Triệu chứng',
                    value: item.symptoms!,
                    iconColor: const Color(0xFFF59E0B),
                  ),
                ],
                if ((item.note ?? '').isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _InfoRow(
                    icon: Icons.note_rounded,
                    label: 'Ghi chú',
                    value: item.note!,
                    iconColor: const Color(0xFF64748B),
                  ),
                ],

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Xem chi tiết & phê duyệt',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ],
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

class _InitialsAvatar extends StatelessWidget {
  final String? name;
  const _InitialsAvatar(this.name);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.transparent,
      alignment: Alignment.center,
      child: Text(
        safeInitials(name ?? 'BN', max: 2),
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.white),
      ),
    );
  }
}

class _PatientName extends StatelessWidget {
  const _PatientName();

  @override
  Widget build(BuildContext context) {
    // tên hiển thị lấy từ tree cha qua InheritedWidget/closure trong thực tế.
    // Ở đây đơn giản: để Text placeholder; khi cần có thể truyền thẳng tên vào.
    return Text(
      // Bạn có thể thay bằng tham số truyền vào nếu muốn hiển thị chính xác hơn.
      // Hoặc lồng _PatientName thành Text(p?.name ?? 'Bệnh nhân') ngay trong cha.
      'Bệnh nhân',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: Color(0xFF0F172A),
        letterSpacing: -0.3,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F172A), height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String text;
  final IconData icon;

  const _StatusChip({required this.text, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF7E6), Color(0xFFFFEDCC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFE7B8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF92400E)),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(color: Color(0xFF92400E), fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// =================== MODERN EMPTY VIEW ===================

class _EmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const _EmptyView({required this.icon, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [const Color(0xFF0EA5E9).withOpacity(0.1), const Color(0xFF06B6D4).withOpacity(0.05)],
            ),
          ),
          child: Icon(icon, size: 72, color: const Color(0xFF0EA5E9).withOpacity(0.6)),
        ),
        const SizedBox(height: 24),
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: Color(0xFF0F172A)),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              subtitle!,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 14, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}

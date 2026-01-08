import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../app_config.dart';

// =================== MAIN APPOINTMENTS SCREEN ===================
class AppointmentsScreen extends StatelessWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: Colors.transparent,
          centerTitle: true,
          flexibleSpace: Container(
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
          title: const Text(
            'Lịch hẹn khám',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: Color(0xFF0F172A),
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0EA5E9).withOpacity(0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: TabBar(
                indicator: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: const Color(0xFF64748B),
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
                tabs: const [
                  Tab(
                    icon: Icon(Icons.upcoming_rounded, size: 18),
                    text: 'Sắp tới',
                    height: 48,
                  ),
                  Tab(
                    icon: Icon(Icons.history_rounded, size: 18),
                    text: 'Lịch sử',
                    height: 48,
                  ),
                ],
              ),
            ),
          ),
        ),
        body: const TabBarView(
          children: [
            UpcomingAppointmentsList(),
            HistoryAppointmentsList(),
          ],
        ),
      ),
    );
  }
}

// =================== UPCOMING TAB ===================
class UpcomingAppointmentsList extends StatefulWidget {
  const UpcomingAppointmentsList({super.key});

  @override
  State<UpcomingAppointmentsList> createState() => _UpcomingAppointmentsListState();
}

class _UpcomingAppointmentsListState extends State<UpcomingAppointmentsList> {
  String _selectedFilter = 'ALL';
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() =>
      fetchAppointments(type: 'upcoming', filter: _selectedFilter);

  Future<void> _refresh() async {
    setState(() => _future = _fetch());
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 140),
        _FilterChips(
          value: _selectedFilter,
          onChanged: (v) {
            setState(() {
              _selectedFilter = v;
              _future = _fetch();
            });
          },
        ),
        const SizedBox(height: 16),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            color: const Color(0xFF0EA5E9),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const _LoadingList();
                }
                if (snapshot.hasError) {
                  return _ErrorView(
                    message: 'Có lỗi xảy ra khi tải dữ liệu',
                    onRetry: _refresh,
                  );
                }
                final items = snapshot.data ?? const [];
                if (items.isEmpty) {
                  return const _EmptyView(
                    icon: Icons.event_available_rounded,
                    title: 'Chưa có lịch hẹn sắp tới',
                    subtitle: 'Các cuộc hẹn khám sắp tới của bạn sẽ hiển thị ở đây',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (_, i) => _AppointmentCard(data: items[i]),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// =================== HISTORY TAB ===================
class HistoryAppointmentsList extends StatefulWidget {
  const HistoryAppointmentsList({super.key});

  @override
  State<HistoryAppointmentsList> createState() => _HistoryAppointmentsListState();
}

class _HistoryAppointmentsListState extends State<HistoryAppointmentsList> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = fetchAppointments(type: 'history');
  }

  Future<void> _refresh() async {
    setState(() => _future = fetchAppointments(type: 'history'));
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 140),
      child: RefreshIndicator(
        onRefresh: _refresh,
        color: const Color(0xFF0EA5E9),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const _LoadingList();
            }
            if (snapshot.hasError) {
              return _ErrorView(
                message: 'Có lỗi xảy ra khi tải dữ liệu',
                onRetry: _refresh,
              );
            }
            final items = snapshot.data ?? const [];
            if (items.isEmpty) {
              return const _EmptyView(
                icon: Icons.history_rounded,
                title: 'Chưa có lịch sử khám',
                subtitle: 'Các cuộc hẹn đã hoàn thành sẽ được lưu lại ở đây',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (_, i) => _AppointmentCard(data: items[i], isHistory: true),
            );
          },
        ),
      ),
    );
  }
}

// =================== FILTER CHIPS ===================
class _FilterChips extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _FilterChips({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final opts = const [
      ('ALL', 'Tất cả', Icons.apps_rounded),
      ('PENDING', 'Chờ duyệt', Icons.schedule_rounded),
      ('CONFIRMED', 'Đã xác nhận', Icons.check_circle_rounded),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          for (final (k, label, icon) in opts) ...[
            _FilterChip(
              label: label,
              icon: icon,
              isSelected: value == k,
              onTap: () => onChanged(k),
            ),
            const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }
}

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
              color: isSelected
                  ? const Color(0xFF0EA5E9)
                  : const Color(0xFFE2E8F0),
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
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
  final Map<String, dynamic> data;
  final bool isHistory;
  const _AppointmentCard({required this.data, this.isHistory = false});

  @override
  Widget build(BuildContext context) {
    final title = (data['title'] ?? '').toString();
    // Lấy đúng giờ khám mới nhất (BE trả về)
    final dateStr = _formatDateTime(data['appointmentTime'] ?? data['startTime'] ?? data['date']);
    final doctorName = (data['doctorName'] ?? 'Bác sĩ').toString();
    final status = (data['status'] ?? 'PENDING').toString();
    final avatar = (data['avatar'] ?? '').toString();

    final statusCfg = _statusStyle(status);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Mở chi tiết: $title'),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0EA5E9).withOpacity(0.04),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.all(14),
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
                        child: avatar.isNotEmpty
                            ? ClipOval(
                                child: Image.network(
                                  avatar,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.medical_services_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                              )
                            : const Icon(
                                Icons.medical_services_rounded,
                                color: Colors.white,
                                size: 24,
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
                          child: Icon(
                            isHistory ? Icons.done_rounded : Icons.videocam_rounded,
                            size: 12,
                            color: isHistory ? const Color(0xFF10B981) : const Color(0xFF0EA5E9),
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
                          doctorName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Color(0xFF0F172A),
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusCfg.bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: statusCfg.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusCfg.icon, size: 12, color: statusCfg.fg),
                        const SizedBox(width: 4),
                        Text(
                          statusCfg.text,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                            color: statusCfg.fg,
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
                      dateStr,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: const Color(0xFF0EA5E9).withOpacity(0.5),
                    size: 20,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  _StatusStyle _statusStyle(String s) {
    switch (s.toUpperCase()) {
      case 'CONFIRMED':
        return _StatusStyle(
          'Đã xác nhận',
          bg: const Color(0xFFECFDF5),
          border: const Color(0xFFA7F3D0),
          fg: const Color(0xFF059669),
          icon: Icons.check_circle_rounded,
        );
      case 'CANCELLED':
        return _StatusStyle(
          'Đã hủy',
          bg: const Color(0xFFFEF2F2),
          border: const Color(0xFFFECACA),
          fg: const Color(0xFFDC2626),
          icon: Icons.cancel_rounded,
        );
      case 'COMPLETED':
        return _StatusStyle(
          'Hoàn thành',
          bg: const Color(0xFFF0F9FF),
          border: const Color(0xFFBAE6FD),
          fg: const Color(0xFF0284C7),
          icon: Icons.done_all_rounded,
        );
      default:
        return _StatusStyle(
          'Chờ duyệt',
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          fg: const Color(0xFFD97706),
          icon: Icons.schedule_rounded,
        );
    }
  }
}

class _StatusStyle {
  final String text;
  final Color bg;
  final Color border;
  final Color fg;
  final IconData icon;
  _StatusStyle(
    this.text, {
    required this.bg,
    required this.border,
    required this.fg,
    required this.icon,
  });
}

// =================== EMPTY VIEW ===================
class _EmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyView({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40.0),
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
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 14,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =================== ERROR VIEW ===================
class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFEF4444).withOpacity(0.1),
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 56,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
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
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onRetry,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Thử lại',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =================== LOADING VIEW ===================
class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      itemBuilder: (_, __) => Container(
        height: 120,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Center(
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: const Color(0xFF0EA5E9).withOpacity(0.3),
          ),
        ),
      ),
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemCount: 5,
    );
  }
}

// =================== FORMAT DATE/TIME ===================
String _formatDateTime(dynamic dt) {
  if (dt == null) return '';
  DateTime date;
  if (dt is String) {
    date = DateTime.tryParse(dt) ?? DateTime.now();
  } else if (dt is DateTime) {
    date = dt;
  } else {
    return dt.toString();
  }
  return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}  '
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

// =================== API FETCH ===================
Future<List<Map<String, dynamic>>> fetchAppointments({
  required String type,
  String filter = 'ALL',
}) async {
  final base = await AppConfig.apiBase();
  final uri = Uri.parse('$base/appointments?type=$type&filter=$filter');

  final res = await http.get(uri);
  if (res.statusCode == 200) {
    final list = json.decode(res.body);
    return (list as List).map((e) => Map<String, dynamic>.from(e)).toList();
  } else {
    throw Exception('Không thể tải dữ liệu');
  }
}

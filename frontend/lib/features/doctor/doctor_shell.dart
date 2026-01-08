import 'package:flutter/material.dart';
import '../../models/user_profile.dart';
import 'schedule/doctor_schedule_screen.dart';
import 'patients/doctor_patients_screen.dart';
import 'profile/doctor_profile_screen.dart';
// NEW:
import 'appointments/doctor_pending_requests_screen.dart';
import 'dashboard/doctor_dashboard_screen.dart';
import '../../features/notifications/notifications_screen.dart';

class DoctorShell extends StatefulWidget {
  final UserProfile user;
  const DoctorShell({super.key, required this.user});

  @override
  State<DoctorShell> createState() => _DoctorShellState();
}

class _DoctorShellState extends State<DoctorShell> {
  int _idx = 0;

  // ép kiểu id -> int cho màn pending
  int get _doctorId => int.tryParse(widget.user.id.toString()) ?? 0;

  List<Widget> get _pages => <Widget>[
        // Dashboard (đã gộp với Doanh thu)
        DoctorDashboardScreen(user: widget.user),
        DoctorPendingRequestsScreen(doctorId: _doctorId),
        DoctorScheduleScreen(user: widget.user),
        DoctorPatientsScreen(user: widget.user),
        const NotificationsScreen(), // Thêm màn hình thông báo
        DoctorProfileScreen(user: widget.user),
      ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (_idx >= _pages.length) _idx = _pages.length - 1;

    return Scaffold(
      body: IndexedStack(index: _idx, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _idx,
        onDestinationSelected: (v) => setState(() => _idx = v),
        // withOpacity() deprecated → dùng withValues(alpha: ...)
        indicatorColor: cs.primary.withValues(alpha: 0.12),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.pending_actions_outlined), label: 'Yêu cầu'),
          NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Lịch khám'),
          NavigationDestination(icon: Icon(Icons.group_outlined), label: 'Bệnh nhân'),
          NavigationDestination(icon: Icon(Icons.notifications_outlined), label: 'Thông báo'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Hồ sơ'),
        ],
      ),
    );
  }
}

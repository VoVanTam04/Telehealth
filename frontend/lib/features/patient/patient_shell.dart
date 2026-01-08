import 'package:flutter/material.dart';
import '../../models/user_profile.dart';
import 'patient_home_screen.dart';
import 'appointments/appointments_screen.dart';
// ❌ Xoá: import '../chat/messages_screen.dart';
import 'profile/profile_screen.dart';

class PatientShell extends StatefulWidget {
  final UserProfile user;
  const PatientShell({super.key, required this.user});

  @override
  State<PatientShell> createState() => _PatientShellState();
}

class _PatientShellState extends State<PatientShell> {
  int _idx = 0;
  late UserProfile _user = widget.user;

  void _refreshUser(UserProfile newUser) {
    setState(() => _user = newUser);
  }

  // Chỉ còn 3 trang: Home, Appointments, Profile
  List<Widget> get _pages => [
        PatientHomeScreen(user: _user),
        AppointmentsScreen(user: _user),
        ProfileScreen(user: _user, onProfileUpdated: _refreshUser),
      ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // Phòng hờ nếu _idx > số trang (khi hot-reload, vv.)
    if (_idx >= _pages.length) _idx = _pages.length - 1;

    return Scaffold(
      body: IndexedStack(index: _idx, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _idx,
        onDestinationSelected: (v) => setState(() => _idx = v),
        indicatorColor: cs.primary.withOpacity(0.12),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Trang chủ'),
          NavigationDestination(icon: Icon(Icons.event_note_outlined), label: 'Lịch hẹn'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Hồ sơ'),
        ],
      ),
    );
  }
}

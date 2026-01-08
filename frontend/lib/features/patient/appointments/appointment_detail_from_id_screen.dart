import 'package:flutter/material.dart';
import '../../../models/appointment.dart';
import '../../../services/appointment_service.dart';
import '../../../services/session_service.dart';
import 'appointment_detail_screen.dart';

class AppointmentDetailFromIdScreen extends StatefulWidget {
  final int appointmentId;
  const AppointmentDetailFromIdScreen({super.key, required this.appointmentId});

  @override
  State<AppointmentDetailFromIdScreen> createState() => _AppointmentDetailFromIdScreenState();
}

class _AppointmentDetailFromIdScreenState extends State<AppointmentDetailFromIdScreen> {
  Appointment? _appt;
  bool _loading = true;
  String _userName = '';
  String _userId = '';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    setState(() => _loading = true);
    try {
      final sess = SessionService.I;
      final uid = int.tryParse(sess.user?.id.toString() ?? '') ?? 0;
      _userId = sess.user?.id.toString() ?? '';
      _userName = sess.user?.name ?? '';
      if (uid > 0) {
        // ALWAYS get the latest list from API, so updated appointment time is reflected!
        final list = await AppointmentService().listMine(role: 'patient', userId: uid);
        final found = list.where((e) => int.tryParse(e.id) == widget.appointmentId).toList();
        if (found.isNotEmpty) {
          if (!mounted) return;
          setState(() {
            _appt = found.first;
          });
        }
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_appt == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chi tiết lịch hẹn')),
        body: const Center(child: Text('Không tìm thấy cuộc hẹn')),
      );
    }
    // Passes the latest _appt.time to detail screen
    return AppointmentDetailScreen(appt: _appt!, userName: _userName, userId: _userId);
  }
}

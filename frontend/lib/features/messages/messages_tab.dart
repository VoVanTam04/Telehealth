import 'package:flutter/material.dart';
import '../../models/user_profile.dart';
import '../../services/appointments_api.dart';
import '../../app_config.dart';
import '../../screens/chat_screen.dart';
import '../../utils/initials.dart';
import '../../widgets/safe_avatar.dart';

class MessagesTab extends StatefulWidget {
  final UserProfile currentUser;
  final bool isDoctor; // true: màn bác sĩ, false: bệnh nhân

  const MessagesTab({super.key, required this.currentUser, required this.isDoctor});

  @override
  State<MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<MessagesTab> {
  bool _loading = true;
  String _apiBase = '';
  String _baseUrl = ''; // Base URL không có /api (cho avatar)
  List<AppointmentBrief> _items = [];

  int get _uid => int.tryParse(widget.currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    _apiBase = await AppConfig.apiBase();
    _baseUrl = await AppConfig.socketBase(); // Cho avatar (không có /api)
    await _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = widget.isDoctor
          ? await AppointmentsApi.listForDoctor(_uid)
          : await AppointmentsApi.listForPatient(_uid);
      if (!mounted) return;
      setState(() => _items = data);
    } catch (_) {
      if (!mounted) return;
      setState(() => _items = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openChat(AppointmentBrief appt) {
    final roomId = 'appointment:${appt.id}';
    final senderId = widget.isDoctor ? 'doctor_$_uid' : 'patient_$_uid';
    final senderName = widget.currentUser.name.isNotEmpty
        ? widget.currentUser.name
        : (widget.isDoctor ? 'Bác sĩ' : 'Bệnh nhân');

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          roomId: roomId,
          senderId: senderId,
          senderName: senderName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tin nhắn')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tin nhắn')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _items.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 120),
                  Center(child: Text('Chưa có hội thoại nào')),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final a = _items[i];

                  String? avatar = a.otherAvatar;
                  if (avatar != null && avatar.isNotEmpty && !avatar.startsWith('http')) {
                    avatar = '$_baseUrl${avatar.startsWith('/') ? avatar : '/$avatar'}';
                  }

                  return ListTile(
                    onTap: () => _openChat(a),
                    leading: SafeAvatar(
                      avatarUrl: avatar,
                      name: a.otherName,
                      radius: 20,
                      maxInitials: 1,
                    ),
                    title: Text(a.otherName, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(a.status, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right),
                  );
                },
              ),
      ),
    );
  }
}

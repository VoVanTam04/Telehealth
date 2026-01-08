// lib/features/patient/patient_home_screen.dart
import 'package:flutter/material.dart';
import 'dart:ui';

import '../../models/user_profile.dart';
import '../../app_config.dart';
import '../../services/doctor_service.dart';
import '../../services/session_service.dart';
import '../booking/book_appointment_screen.dart';
import '../video/agora_call_page.dart';
import '../video/video_call_checkin_screen.dart';
import '../../screens/chat_screen.dart';
import '../../utils/initials.dart';
import '../notifications/notifications_screen.dart';
import '../../services/notification_service.dart';
import '../../widgets/safe_avatar.dart';
import '../chatbot/chatbot_screen.dart';

class PatientHomeScreen extends StatefulWidget {
  final UserProfile user;
  const PatientHomeScreen({super.key, required this.user});

  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> with SingleTickerProviderStateMixin {
  List<DoctorBrief> _doctors = const [];
  bool _loadingDoctors = true;
  String? _selectedSpecialty;
  List<String> _specialties = [];
  String _apiBase = '';
  String _baseUrl = ''; // Base URL không có /api (cho avatar)
  int _notifCount = 0;
  final _notificationService = NotificationService();
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  // Lấy user từ SessionService để tự động cập nhật khi profile thay đổi
  UserProfile get _currentUser => SessionService.I.user ?? widget.user;
  int get _patientId => int.tryParse(_currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _animController.forward();
    _bootstrap();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    _apiBase = await AppConfig.apiBase();
    _baseUrl = await AppConfig.socketBase(); // Cho avatar (không có /api)
    if (!mounted) return;
    setState(() {});
    _loadDoctors();
    _loadNotificationCount();
  }

  Future<void> _loadNotificationCount() async {
    try {
      final count = await _notificationService.getUnreadCount();
      if (!mounted) return;
      setState(() => _notifCount = count);
    } catch (_) {
      // Ignore errors
    }
  }

  void _extractSpecialties(List<DoctorBrief> doctors) {
    final specs = doctors
        .map((e) => e.specialty ?? '')
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    setState(() => _specialties = specs);
  }

  Future<void> _loadDoctors() async {
    setState(() => _loadingDoctors = true);
    try {
      final data = await DoctorService().listDoctors(specialty: _selectedSpecialty);
      if (!mounted) return;
      setState(() => _doctors = data);
      _extractSpecialties(data);
    } catch (_) {
      if (!mounted) return;
      setState(() => _doctors = const []);
    } finally {
      if (mounted) setState(() => _loadingDoctors = false);
    }
  }

  Future<DoctorBrief?> _pickDoctor(BuildContext context) async {
    if (_doctors.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa có bác sĩ khả dụng')),
      );
      return null;
    }
    return showModalBottomSheet<DoctorBrief>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.7,
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Chọn bác sĩ',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _doctors.length,
                  itemBuilder: (_, i) {
                    final d = _doctors[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(12),
                        leading: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF667eea),
                                const Color(0xFF764ba2).withOpacity(0.8),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Center(
                            child: Text(
                              safeInitials(d.name, max: 1),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          d.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(d.specialty ?? ''),
                        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                        onTap: () => Navigator.pop(sheetCtx, d),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openChatWithDoctor(DoctorBrief doc) {
    final currentUser = _currentUser;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          roomId: 'patient_${_patientId}_doctor_${doc.id}',
          senderId: 'patient_$_patientId',
          senderName: currentUser.name.trim().isNotEmpty ? currentUser.name : 'Bệnh nhân',
        ),
      ),
    );
  }

  Future<void> _startVideoWithDoctor(DoctorBrief doc) async {
    final currentUser = _currentUser;
    final channel = 'call_patient_${_patientId}_doctor_${doc.id}';
    final chatRoom = 'patient_${_patientId}_doctor_${doc.id}';

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoCallCheckInScreen(
          appointmentId: channel,
          isDoctor: false,
          chatRoomId: chatRoom,
          senderId: 'patient_$_patientId',
          senderName: currentUser.name.trim().isNotEmpty ? currentUser.name : 'Bệnh nhân',
        ),
      ),
    );
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const NotificationsScreen(),
      ),
    );
    if (!mounted) return;
    // Reload count sau khi quay lại
    _loadNotificationCount();
  }

  @override
  Widget build(BuildContext context) {
    // Dùng ValueListenableBuilder để tự động rebuild khi user thay đổi
    return ValueListenableBuilder<UserProfile?>(
      valueListenable: SessionService.I.userNotifier,
      builder: (context, sessionUser, _) {
        // Lấy user mới nhất từ SessionService
        final currentUser = sessionUser ?? widget.user;
    String? userAvatarUrl;
        final rawAvatar = currentUser.avatar;
    if ((rawAvatar != null) && rawAvatar.toString().isNotEmpty) {
      userAvatarUrl = rawAvatar!.toString().startsWith('http')
          ? rawAvatar.toString()
          : '$_baseUrl${rawAvatar.toString().startsWith('/') ? rawAvatar.toString() : '/${rawAvatar.toString()}'}';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FE),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: RefreshIndicator(
            onRefresh: _loadDoctors,
            color: const Color(0xFF667eea),
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(
                  child: _ModernHeader(
                    userName: currentUser.name,
                    avatarUrl: userAvatarUrl,
                    notifCount: _notifCount,
                    onTapNotifications: _openNotifications,
                  ),
                ),

                // Specialty Filter with Glass Effect
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.9),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.5),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF667eea).withOpacity(0.1),
                                blurRadius: 20,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.local_hospital, color: Colors.white, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _specialties.isEmpty
                                      ? const Text(
                                          'Đang tải chuyên khoa...',
                                          style: TextStyle(color: Colors.grey, fontSize: 15),
                                        )
                                      : DropdownButtonFormField<String>(
                                          isDense: true,
                                          elevation: 8,
                                          menuMaxHeight: 360,
                                          borderRadius: BorderRadius.circular(16),
                                          dropdownColor: Colors.white,
                                          icon: const Icon(Icons.keyboard_arrow_down_rounded),
                                          value: _selectedSpecialty ?? '',
                                          decoration: const InputDecoration(
                                            isDense: true,
                                            border: InputBorder.none,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF1a1a2e),
                                          ),
                                          items: [
                                            const DropdownMenuItem<String>(
                                              value: '',
                                              child: Text('Tất cả chuyên khoa'),
                                            ),
                                            ..._specialties.map(
                                              (s) => DropdownMenuItem<String>(value: s, child: Text(s)),
                                            ),
                                          ],
                                          onChanged: (val) {
                                            setState(() => _selectedSpecialty = (val == '' ? null : val));
                                            _loadDoctors();
                                          },
                                        ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // AI Chatbot Card
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ChatbotScreen(),
                          ),
                        );
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF667eea).withOpacity(0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.smart_toy,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Tư vấn Y tế AI',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Nhận tư vấn sức khỏe 24/7 từ trợ lý AI thông minh',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.9),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios,
                              color: Colors.white,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Doctors Section
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 24,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Bác sĩ nổi bật',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1a1a2e),
                            letterSpacing: -0.5,
                          ),
                        ),
                        const Spacer(),
                        if (_doctors.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  const Color(0xFF667eea).withOpacity(0.15),
                                  const Color(0xFF764ba2).withOpacity(0.15),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF667eea).withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              '${_doctors.length} bác sĩ',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF667eea),
                                fontSize: 13,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                if (_loadingDoctors)
                  const SliverToBoxAdapter(
                    child: SizedBox(
                      height: 120,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF667eea),
                          strokeWidth: 3,
                        ),
                      ),
                    ),
                  )
                else
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 140,
                      child: _doctors.isEmpty
                          ? const Center(
                              child: Text(
                                'Không có bác sĩ nào.',
                                style: TextStyle(fontSize: 16, color: Colors.grey),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              scrollDirection: Axis.horizontal,
                              itemCount: _doctors.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 16),
                              itemBuilder: (context, i) {
                                final d = _doctors[i];
                                final avatarUrl = (d.avatar != null && d.avatar!.isNotEmpty)
                                    ? (d.avatar!.startsWith('http')
                                        ? d.avatar!
                                        : '$_baseUrl${d.avatar!.startsWith('/') ? d.avatar! : '/${d.avatar!}'}')
                                    : null;
                                return _ModernDoctorCard(
                                  doctor: d,
                                  avatarUrl: avatarUrl,
                                  onTap: () async {
                                    final appt = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => BookAppointmentScreenNew(
                                          patientId: _patientId,
                                          preselectedDoctor: d,
                                        ),
                                      ),
                                    );
                                    if (!mounted) return;
                                    if (appt != null) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Đã đặt lịch với ${d.name}.'),
                                          behavior: SnackBarBehavior.floating,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                );
                              },
                            ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 28)),

                // Feature Grid
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _ModernFeatureGrid(
                      items: [
                        FeatureItem(
                          icon: Icons.calendar_month_rounded,
                          label: 'Đặt lịch khám',
                          gradient: const [Color(0xFF667eea), Color(0xFF764ba2)],
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BookAppointmentScreenNew(patientId: _patientId),
                              ),
                            );
                          },
                        ),
                        FeatureItem(
                          icon: Icons.chat_bubble_rounded,
                          label: 'Nhắn tin',
                          gradient: const [Color(0xFFf093fb), Color(0xFFf5576c)],
                          onTap: () async {
                            final d = await _pickDoctor(context);
                            if (d != null) _openChatWithDoctor(d);
                          },
                        ),
                        FeatureItem(
                          icon: Icons.video_call_rounded,
                          label: 'Gọi video',
                          gradient: const [Color(0xFF4facfe), Color(0xFF00f2fe)],
                          onTap: () async {
                            final d = await _pickDoctor(context);
                            if (d != null) await _startVideoWithDoctor(d);
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
        );
      },
    );
  }
}

class _ModernHeader extends StatelessWidget {
  final String userName;
  final String? avatarUrl;
  final int notifCount;
  final VoidCallback onTapNotifications;

  const _ModernHeader({
    required this.userName,
    required this.onTapNotifications,
    this.avatarUrl,
    this.notifCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF667eea),
            const Color(0xFF764ba2).withOpacity(0.9),
          ],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar with glow effect
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withOpacity(0.3),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: SafeAvatar(
                  avatarUrl: avatarUrl,
                  name: userName,
                  radius: 28,
                  backgroundColor: Colors.white,
                  textColor: const Color(0xFF667eea),
                  maxInitials: 2,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Xin chào 👋',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      userName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // Notification bell
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.3),
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onTapNotifications,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(Icons.notifications_rounded, color: Colors.white, size: 24),
                          if (notifCount > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFf5576c),
                                  shape: BoxShape.circle,
                                ),
                                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                                child: Text(
                                  '$notifCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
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
        ],
      ),
    );
  }
}

class _ModernFeatureGrid extends StatelessWidget {
  final List<FeatureItem> items;
  const _ModernFeatureGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 0.85,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => _ModernFeatureTile(item: items[i]),
    );
  }
}

class FeatureItem {
  final IconData icon;
  final String label;
  final List<Color> gradient;
  final VoidCallback onTap;
  const FeatureItem({
    required this.icon,
    required this.label,
    required this.gradient,
    required this.onTap,
  });
}

class _ModernFeatureTile extends StatelessWidget {
  final FeatureItem item;
  const _ModernFeatureTile({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: item.gradient[0].withOpacity(0.15),
                blurRadius: 15,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: item.gradient),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(item.icon, size: 28, color: Colors.white),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  item.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1a1a2e),
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernDoctorCard extends StatelessWidget {
  final DoctorBrief doctor;
  final String? avatarUrl;
  final VoidCallback onTap;
  const _ModernDoctorCard({
    required this.doctor,
    required this.onTap,
    required this.avatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 120,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 15,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                ),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF667eea).withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SafeAvatarContainer(
                avatarUrl: avatarUrl,
                name: doctor.name,
                size: 60,
                backgroundColor: const Color(0xFF667eea),
                textColor: Colors.white,
                maxInitials: 1,
                      borderRadius: BorderRadius.circular(18),
                    ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                doctor.name,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1a1a2e),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              doctor.specialty ?? '',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
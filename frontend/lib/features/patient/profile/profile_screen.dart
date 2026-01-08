import 'package:flutter/material.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';

import '../../../screens/login_screen.dart';
import '../../../app_config.dart';
import '../../../models/user_profile.dart';
import '../../../services/auth_service.dart';
import '../../../services/user_api_service.dart';
import '../../../services/session_service.dart';
import '../../../widgets/change_password_screen.dart';
import '../../../services/avatar_upload_service.dart';
import '../../../utils/initials.dart';
import '../medical_records/patient_medical_records_screen.dart';

typedef ProfileUpdatedCallback = void Function(UserProfile newUser);

class ProfileScreen extends StatefulWidget {
  final UserProfile user;
  final ProfileUpdatedCallback? onProfileUpdated;
  const ProfileScreen({super.key, required this.user, this.onProfileUpdated});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  File? _avatarFile;
  String? _avatarUrl;
  final ImagePicker _picker = ImagePicker();

  String _name = '';
  String _gender = 'Khác';
  DateTime? _dob;
  String _phone = '';
  String _email = '';
  String _address = '';
  final _auth = AuthService();
  final _userApi = UserApiService();
  String _apiBase = '';
  String _baseUrl = ''; // Base URL không có /api (cho avatar)

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _name = widget.user.name;
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation =
        CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _bootstrap();
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    _apiBase = await AppConfig.apiBase();
    _baseUrl = await AppConfig.socketBase(); // Cho avatar (không có /api)
    await _loadUserProfile();
  }

  Future<void> _pickAvatar() async {
    final picked =
        await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      setState(() => _avatarFile = File(picked.path));
      try {
        final ok = await AvatarUploadService.uploadAvatar(
            int.parse(widget.user.id), _avatarFile!);
        if (ok != null) {
          await _loadUserProfile();
          if (!mounted) return;
          _showSnackbar('Cập nhật ảnh đại diện thành công', success: true);
        } else {
          if (!mounted) return;
          _showSnackbar('Lỗi upload ảnh lên server', success: false);
        }
      } catch (e) {
        if (!mounted) return;
        _showSnackbar('Lỗi upload ảnh: $e', success: false);
      }
    }
  }

  Future<void> _loadUserProfile() async {
    try {
      final userMap = await _userApi.getUser(int.parse(widget.user.id));
      if (userMap != null) {
        setState(() {
          _name = userMap['name'] ?? _name;
          _gender = userMap['gender'] ?? 'Khác';
          final birthdayStr = userMap['birthday'];
          _dob = birthdayStr != null && birthdayStr != ''
              ? DateTime.tryParse(birthdayStr)
              : null;
          _phone = userMap['phone'] ?? '';
          _email = userMap['email'] ?? '';
          _address = userMap['address'] ?? '';
          _avatarUrl = userMap['avatar'];
        });
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Xác nhận đăng xuất'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red.shade400,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final jwt = _auth.jwt;
    try {
      if (jwt != null && jwt.isNotEmpty) {
        await SessionService.I.logout();
      }
    } catch (_) {}
    await SessionService.I.clearSession();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _showSnackbar(String message, {required bool success}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(success ? Icons.check_circle : Icons.error, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: success ? Colors.green.shade600 : Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0A0E21) : const Color(0xFFF5F7FA),
      body: CustomScrollView(
        slivers: [
          // Header gradient — tăng height + bám đáy để không overflow
          SliverAppBar(
            expandedHeight: 260, // ↑ tăng nhẹ để dư chỗ
            pinned: true,
            stretch: true,
            backgroundColor: Colors.transparent,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF1E3A8A), const Color(0xFF3B82F6)]
                        : [const Color(0xFF3B82F6), const Color(0xFF60A5FA)],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: FadeTransition(
                    opacity: _fadeAnimation,
                    // bám đáy thay vì center => tránh tràn
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding:
                            const EdgeInsets.fromLTRB(16, 16, 16, 12), // ↓ giảm bottom
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildAvatar(cs),
                            const SizedBox(height: 12),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Text(
                                _name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1, // tránh cao quá
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                _email.isEmpty ? 'Chưa có email' : _email,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.85),
                                  fontSize: 13,
                                ),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
          ),

          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const SizedBox(height: 8),

                _buildModernSection(
                  'Thông tin cá nhân',
                  Icons.person_outline_rounded,
                  isDark,
                  cs,
                  children: [
                    _buildModernField(
                      icon: Icons.badge_outlined,
                      label: 'Họ tên',
                      value: _name,
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final v = await _prompt(context, 'Họ tên', _name);
                        if (v != null && v != _name) {
                          setState(() => _name = v);
                          await _updateProfile({'name': v});
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildModernField(
                      icon: Icons.wc_outlined,
                      label: 'Giới tính',
                      value: _gender,
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final v = await showDialog<String>(
                          context: context,
                          builder: (_) => AlertDialog(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20)),
                            title: const Text('Chọn giới tính'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _genderOption('Nam', Icons.male),
                                _genderOption('Nữ', Icons.female),
                                _genderOption('Khác', Icons.transgender),
                              ],
                            ),
                          ),
                        );
                        if (v != null && v != _gender) {
                          setState(() => _gender = v);
                          await _updateProfile({'gender': v});
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildModernField(
                      icon: Icons.cake_outlined,
                      label: 'Ngày sinh',
                      value: _dob == null ? 'Chưa đặt' : _formatDate(_dob!),
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final now = DateTime.now();
                        final first = now.subtract(const Duration(days: 365 * 100));
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: first,
                          lastDate: now,
                          initialDate: _dob ?? DateTime(2000, 1, 1),
                        );
                        if (picked != null && picked != _dob) {
                          setState(() => _dob = picked);
                          await _updateProfile(
                              {'birthday': picked.toIso8601String()});
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                _buildModernSection(
                  'Thông tin liên hệ',
                  Icons.contact_phone_outlined,
                  isDark,
                  cs,
                  children: [
                    _buildModernField(
                      icon: Icons.phone_outlined,
                      label: 'Số điện thoại',
                      value: _phone.isEmpty ? 'Chưa đặt' : _phone,
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final v = await _prompt(context, 'Số điện thoại', _phone,
                            keyboard: TextInputType.phone);
                        if (v != null && v != _phone) {
                          setState(() => _phone = v);
                          await _updateProfile({'phone': v});
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildModernField(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: _email.isEmpty ? 'Chưa đặt' : _email,
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final v = await _prompt(context, 'Email', _email,
                            keyboard: TextInputType.emailAddress);
                        if (v != null && v != _email) {
                          setState(() => _email = v);
                          await _updateProfile({'email': v});
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildModernField(
                      icon: Icons.location_on_outlined,
                      label: 'Địa chỉ',
                      value: _address.isEmpty ? 'Chưa đặt' : _address,
                      cs: cs,
                      isDark: isDark,
                      onEdit: () async {
                        final v =
                            await _prompt(context, 'Địa chỉ', _address);
                        if (v != null && v != _address) {
                          setState(() => _address = v);
                          await _updateProfile({'address': v});
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                _buildModernSection(
                  'Hồ sơ bệnh án',
                  Icons.medical_information_rounded,
                  isDark,
                  cs,
                  children: [
                    _buildActionTile(
                      icon: Icons.medical_information_rounded,
                      title: 'Xem hồ sơ bệnh án',
                      subtitle: 'Xem lịch sử khám bệnh của bạn',
                      cs: cs,
                      isDark: isDark,
                      color: Colors.blue.shade600,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PatientMedicalRecordsScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                _buildModernSection(
                  'Bảo mật & Cài đặt',
                  Icons.security_outlined,
                  isDark,
                  cs,
                  children: [
                    _buildActionTile(
                      icon: Icons.lock_reset,
                      title: 'Đổi mật khẩu',
                      subtitle: 'Cập nhật mật khẩu bảo mật',
                      cs: cs,
                      isDark: isDark,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChangePasswordScreen(
                              email: widget.user.email,
                              onChangePassword: _auth.changePassword,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    _buildActionTile(
                      icon: Icons.logout,
                      title: 'Đăng xuất',
                      subtitle: 'Đăng xuất khỏi tài khoản',
                      cs: cs,
                      isDark: isDark,
                      color: Colors.red.shade400,
                      onTap: _logout,
                    ),
                  ],
                ),
                const SizedBox(height: 32),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar(ColorScheme cs) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: _avatarFile != null
              ? CircleAvatar(radius: 50, backgroundImage: FileImage(_avatarFile!))
              : (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                  ? CircleAvatar(
                      radius: 50,
                      backgroundImage: NetworkImage(
                        _avatarUrl!.startsWith('http')
                            ? _avatarUrl!
                            : '$_baseUrl${_avatarUrl!.startsWith('/') ? _avatarUrl! : '/${_avatarUrl!}'}',
                      ),
                    )
                  : CircleAvatar(
                      radius: 50,
                      backgroundColor: Colors.white,
                      child: Text(
                        safeInitials(_name, max: 1),
                        style: TextStyle(
                          color: cs.primary,
                          fontWeight: FontWeight.w800,
                          fontSize: 32,
                        ),
                      ),
                    ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: GestureDetector(
            onTap: _pickAvatar,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.primary,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withOpacity(0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModernSection(String title, IconData icon, bool isDark,
      ColorScheme cs, {required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color:
                (isDark ? Colors.black : Colors.grey.shade300).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: cs.primary, size: 24),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildModernField({
    required IconData icon,
    required String label,
    required String value,
    required ColorScheme cs,
    required bool isDark,
    required VoidCallback onEdit,
  }) {
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: cs.primary, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      color: isDark ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.edit_outlined, color: cs.primary.withOpacity(0.6), size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required ColorScheme cs,
    required bool isDark,
    required VoidCallback onTap,
    Color? color,
  }) {
    final effectiveColor = color ?? cs.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: effectiveColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: effectiveColor, size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                color: isDark ? Colors.grey.shade600 : Colors.grey.shade400),
          ],
        ),
      ),
    );
  }

  Widget _genderOption(String label, IconData icon) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      onTap: () => Navigator.pop(context, label),
    );
    }

  String _formatDate(DateTime date) {
    const months = [
      'Tháng 1','Tháng 2','Tháng 3','Tháng 4','Tháng 5','Tháng 6',
      'Tháng 7','Tháng 8','Tháng 9','Tháng 10','Tháng 11','Tháng 12'
    ];
    return '${date.day} ${months[date.month - 1]}, ${date.year}';
  }

  Future<String?> _prompt(BuildContext context, String title, String initial,
      {TextInputType? keyboard}) async {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: keyboard,
          autofocus: true,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateProfile(Map<String, dynamic> data) async {
    try {
      await _userApi.updateUserProfile(int.parse(widget.user.id), data);
      await _loadUserProfile();
      
      // 🔥 Cập nhật SessionService để các màn hình khác tự động cập nhật
      try {
        final updatedUserMap = await _userApi.getUser(int.parse(widget.user.id));
        if (updatedUserMap != null) {
          final updatedUser = UserProfile.fromJson(updatedUserMap);
          await SessionService.I.updateUser(updatedUser);
          // Gọi callback để parent (PatientShell) cũng cập nhật
          if (widget.onProfileUpdated != null) {
            widget.onProfileUpdated!(updatedUser);
          }
        }
      } catch (_) {}
      
      if (!mounted) return;
      _showSnackbar('Cập nhật hồ sơ thành công', success: true);
    } catch (e) {
      if (!mounted) return;
      _showSnackbar('Cập nhật thất bại: $e', success: false);
    }
  }
}

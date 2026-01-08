import 'package:flutter/material.dart';
import '../../../screens/login_screen.dart';
import '../../../app_config.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../../services/avatar_upload_service.dart';
import '../../../models/user_profile.dart';
import '../../../services/doctor_service.dart';
import '../../../services/auth_service.dart';
import '../../../widgets/change_password_screen.dart';
import '../../../services/session_service.dart';
import '../../../services/review_service.dart' show ReviewService, Review;
import '../../../utils/initials.dart';
import '../reviews/doctor_reviews_screen.dart';
import '../journal/doctor_medical_journal_screen.dart';

final _auth = AuthService();

class DoctorProfileScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorProfileScreen({super.key, required this.user});

  @override
  State<DoctorProfileScreen> createState() => _DoctorProfileScreenState();
}

class _DoctorProfileScreenState extends State<DoctorProfileScreen> {
  File? _avatarFile;
  String? _avatarUrl;
  String _apiBase = '';
  String _baseUrl = ''; // Base URL không có /api (cho avatar)

  final ImagePicker _picker = ImagePicker();

  String _name = '';
  String _specialty = '';
  String _city = '';
  int _fee = 0;
  String _bank = '';
  String _account = '';
  
  // 🔥 NEW: Thông tin bổ sung
  String _bio = '';
  int _experienceYears = 0;
  String _qualifications = '';

  bool _loading = true;
  bool _saving = false;

  // Review stats
  double? _averageRating;
  int _totalReviews = 0;
  List<Review> _reviews = [];
  bool _loadingReviews = false;

  bool _openToday = true;
  TimeOfDay _start = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 17, minute: 0);
  int _slotStepMin = 30;

  final _banks = const [
    'bidv','techcombank','vietcombank','acb','mbbank','vpbank','tpbank','sacombank','agribank'
  ];

  int get _doctorId {
    final dynamic anyId = widget.user.id;
    if (anyId is int) return anyId;
    if (anyId is String) return int.tryParse(anyId) ?? 0;
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _name = widget.user.name;
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    _apiBase = await AppConfig.apiBase();
    _baseUrl = await AppConfig.socketBase(); // Cho avatar (không có /api)
    await _loadProfile();
    await _loadReviews();
  }

  Future<void> _loadReviews() async {
    setState(() => _loadingReviews = true);
    try {
      print('[DoctorProfile] Loading reviews for doctorId: $_doctorId');
      final reviewService = ReviewService();
      final stats = await reviewService.getDoctorRatingStats(_doctorId);
      print('[DoctorProfile] Stats loaded: ${stats.averageRating}, ${stats.totalReviews}');
      final reviews = await reviewService.getDoctorReviews(_doctorId, limit: 10);
      print('[DoctorProfile] Reviews loaded: ${reviews.length}');
      if (!mounted) return;
      setState(() {
        _averageRating = stats.averageRating;
        _totalReviews = stats.totalReviews;
        _reviews = reviews;
      });
    } catch (e) {
      print('[DoctorProfile] Error loading reviews: $e');
      // Hiển thị lỗi để debug
      if (mounted) {
        // Chỉ hiển thị snackbar nếu không phải lỗi 404 (chưa có đánh giá)
        if (e.toString().contains('404') == false) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Lỗi tải đánh giá: $e'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        setState(() {
          _averageRating = null;
          _totalReviews = 0;
          _reviews = [];
        });
      }
    } finally {
      if (mounted) setState(() => _loadingReviews = false);
    }
  }

  Future<void> _pickAvatar() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      setState(() => _avatarFile = File(picked.path));
      try {
        final ok = await AvatarUploadService.uploadAvatar(_doctorId, _avatarFile!);
        if (ok != null) {
          await _loadProfile();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cập nhật ảnh đại diện thành công')));
        } else {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lỗi upload ảnh lên server')));
        }
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi upload ảnh: $e')));
      }
    }
  }

  TimeOfDay _parseHHmm(String? s, {TimeOfDay fallback = const TimeOfDay(hour: 8, minute: 0)}) {
    if (s == null || s.isEmpty) return fallback;
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
    if (m == null) return fallback;
    final h = (int.tryParse(m.group(1)!) ?? 0).clamp(0, 23);
    final mm = (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59);
    return TimeOfDay(hour: h, minute: mm);
  }

  String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _loadProfile() async {
    setState(() => _loading = true);
    try {
      final doc = await DoctorService().getDoctor(_doctorId);
      setState(() {
        _name = doc.name;
        _specialty = (doc.specialty ?? '').trim();
        _fee = doc.fee ?? 0;
        _bank = (doc.bank ?? 'bidv').toLowerCase();
        _account = (doc.bankAccount ?? '').trim();
        _city = (doc.city ?? '').trim();
        _avatarUrl = doc.avatar;
        _start = _parseHHmm(doc.workStart, fallback: const TimeOfDay(hour: 8, minute: 0));
        _end = _parseHHmm(doc.workEnd, fallback: const TimeOfDay(hour: 17, minute: 0));
        _slotStepMin = (doc.slotIntervalMin ?? 30).clamp(10, 180);
        // 🔥 NEW: Thông tin bổ sung
        _bio = (doc.bio ?? '').trim();
        _experienceYears = doc.experienceYears ?? 0;
        _qualifications = (doc.qualifications ?? '').trim();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không tải được hồ sơ: $e')));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    try {
      await DoctorService().updateProfile(
        id: _doctorId,
        name: _name,
        specialty: _specialty.isEmpty ? null : _specialty,
        fee: _fee < 0 ? 0 : _fee,
        bank: _bank.isEmpty ? null : _bank.toLowerCase(),
        bankAccount: _account.isEmpty ? null : _account,
        city: _city.isEmpty ? null : _city,
        workStart: _fmt(_start),
        workEnd: _fmt(_end),
        slotIntervalMin: _slotStepMin,
        bio: _bio.isEmpty ? null : _bio,
        experienceYears: _experienceYears <= 0 ? null : _experienceYears,
        qualifications: _qualifications.isEmpty ? null : _qualifications,
      );
      
      // 🔥 Cập nhật SessionService để các màn hình khác tự động cập nhật
      try {
        final updatedDoc = await DoctorService().getDoctor(_doctorId);
        final updatedUser = UserProfile(
          id: updatedDoc.id.toString(),
          name: updatedDoc.name,
          email: updatedDoc.email ?? widget.user.email,
          role: widget.user.role,
          avatar: updatedDoc.avatar,
        );
        await SessionService.I.updateUser(updatedUser);
      } catch (_) {}
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu hồ sơ bác sĩ')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lưu thất bại: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text(
          'Hồ sơ bác sĩ',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
        ),
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          IconButton(
            onPressed: _loading ? null : _loadProfile,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Tải lại',
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: (_loading || _saving) ? null : _saveProfile,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 20),
              label: const Text('Lưu', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Avatar section
                Center(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: cs.primary.withOpacity(0.15),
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
                                    backgroundColor: cs.primaryContainer,
                                    child: Text(
                                      safeInitials(_name, max: 1),
                                      style: TextStyle(
                                        color: cs.onPrimaryContainer,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 32,
                                      ),
                                    ),
                                  ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [cs.primary, cs.secondary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: cs.primary.withOpacity(0.3),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _pickAvatar,
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                _section('Thông tin cá nhân', Icons.person_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      _modernTile(
                        icon: Icons.badge_outlined,
                        label: 'Họ tên',
                        value: _name,
                        onTap: () async {
                          final v = await _prompt('Họ tên', _name);
                          if (v != null) setState(() => _name = v);
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.medical_services_outlined,
                        label: 'Chuyên khoa',
                        value: _specialty.isEmpty ? 'Chưa có' : _specialty,
                        onTap: () async {
                          final v = await _prompt('Chuyên khoa', _specialty);
                          if (v != null) setState(() => _specialty = v);
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.location_city_outlined,
                        label: 'Thành phố',
                        value: _city.isEmpty ? 'Chưa có' : _city,
                        onTap: () async {
                          final v = await _prompt('Thành phố', _city);
                          if (v != null) setState(() => _city = v);
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.payments_outlined,
                        label: 'Phí khám',
                        value: '${_fee.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} đ',
                        onTap: () async {
                          final v = await _prompt('Phí khám (đ)', _fee.toString(), keyboard: TextInputType.number);
                          if (v != null) {
                            final n = int.tryParse(v.replaceAll('.', '').replaceAll(',', '')) ?? 0;
                            setState(() => _fee = n < 0 ? 0 : n);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 🔥 NEW: Thông tin bổ sung
                _section('Thông tin bổ sung', Icons.info_outline_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      _modernTile(
                        icon: Icons.description_outlined,
                        label: 'Giới thiệu',
                        value: _bio.isEmpty ? 'Chưa có' : (_bio.length > 50 ? '${_bio.substring(0, 50)}...' : _bio),
                        onTap: () async {
                          final v = await _promptMultiLine('Giới thiệu về bác sĩ', _bio);
                          if (v != null) setState(() => _bio = v);
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.work_outline_rounded,
                        label: 'Kinh nghiệm',
                        value: _experienceYears <= 0 ? 'Chưa có' : '$_experienceYears năm',
                        onTap: () async {
                          final v = await _prompt('Số năm kinh nghiệm', _experienceYears.toString(), keyboard: TextInputType.number);
                          if (v != null) {
                            final n = int.tryParse(v) ?? 0;
                            setState(() => _experienceYears = n < 0 ? 0 : n);
                          }
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.school_outlined,
                        label: 'Bằng cấp/Chứng chỉ',
                        value: _qualifications.isEmpty ? 'Chưa có' : (_qualifications.length > 50 ? '${_qualifications.substring(0, 50)}...' : _qualifications),
                        onTap: () async {
                          final v = await _promptMultiLine('Bằng cấp và chứng chỉ', _qualifications);
                          if (v != null) setState(() => _qualifications = v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                _section('Thời gian làm việc', Icons.access_time_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _openToday ? cs.primaryContainer : cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.event_available_rounded,
                                color: _openToday ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Nhận khám hôm nay',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  Text(
                                    _openToday ? 'Đang mở' : 'Đã đóng',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: _openToday,
                              onChanged: (v) => setState(() => _openToday = v),
                            ),
                          ],
                        ),
                      ),
                      _divider(),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(child: _timeTile(context, 'Bắt đầu', _start, (t) => setState(() => _start = t))),
                            const SizedBox(width: 12),
                            Expanded(child: _timeTile(context, 'Kết thúc', _end, (t) => setState(() => _end = t))),
                          ],
                        ),
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.timer_outlined,
                        label: 'Bước slot',
                        value: '$_slotStepMin phút',
                        onTap: () async {
                          final v = await _prompt('Bước slot (10–180 phút)', '$_slotStepMin', keyboard: TextInputType.number);
                          if (v != null) {
                            final n = int.tryParse(v) ?? _slotStepMin;
                            setState(() => _slotStepMin = n.clamp(10, 180));
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                _section('Ngân hàng nhận tiền', Icons.account_balance_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      _modernTile(
                        icon: Icons.account_balance_wallet_outlined,
                        label: 'Ngân hàng',
                        value: _bank.isEmpty ? 'Chưa chọn' : _bank.toUpperCase(),
                        onTap: () async {
                          final v = await _pickBank();
                          if (v != null) setState(() => _bank = v);
                        },
                      ),
                      _divider(),
                      _modernTile(
                        icon: Icons.credit_card_outlined,
                        label: 'Số tài khoản',
                        value: _account.isEmpty ? 'Chưa có' : _account,
                        onTap: () async {
                          final v = await _prompt('Số tài khoản', _account, keyboard: TextInputType.number);
                          if (v != null) setState(() => _account = v);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 🔥 NEW: Đánh giá của bệnh nhân
                Row(
                  children: [
                    _section('Đánh giá của bệnh nhân', Icons.star_rounded),
                    const Spacer(),
                    if (_loadingReviews)
                      const Padding(
                        padding: EdgeInsets.only(right: 16),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        icon: const Icon(Icons.refresh_rounded),
                        onPressed: _loadReviews,
                        tooltip: 'Tải lại đánh giá',
                      ),
                  ],
                ),
                _modernCard(
                  child: Column(
                    children: [
                      // Rating summary
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.amber.shade400,
                                    Colors.orange.shade400,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Icon(
                                Icons.star_rounded,
                                color: Colors.white,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (_totalReviews > 0 && _averageRating != null && _averageRating! > 0) ...[
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          _averageRating!.toStringAsFixed(1),
                                          style: TextStyle(
                                            fontSize: 32,
                                            fontWeight: FontWeight.bold,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 6),
                                          child: Text(
                                            '/ 5.0',
                                            style: TextStyle(
                                              fontSize: 18,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$_totalReviews đánh giá',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ] else ...[
                                    Text(
                                      'Chưa có đánh giá',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Bệnh nhân sẽ đánh giá sau khi hoàn thành cuộc hẹn',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Nút xem đánh giá
                      if (_totalReviews > 0) ...[
                        _divider(),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DoctorReviewsScreen(
                                    doctorId: _doctorId,
                                    doctorName: _name,
                                  ),
                                ),
                              ).then((_) {
                                // Reload reviews sau khi quay lại
                                _loadReviews();
                              });
                            },
                            icon: const Icon(Icons.star_rounded, size: 20),
                            label: Text(
                              'Xem tất cả $_totalReviews đánh giá',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              backgroundColor: Colors.amber.shade600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Nhật ký khám bệnh
                _section('Nhật ký khám bệnh', Icons.medical_information_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      _modernTile(
                        icon: Icons.history_rounded,
                        label: 'Xem nhật ký khám bệnh',
                        value: 'Lịch sử các ca khám đã hoàn thành',
                        showChevron: true,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DoctorMedicalJournalScreen(
                                user: widget.user,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                _section('Bảo mật', Icons.security_rounded),
                _modernCard(
                  child: Column(
                    children: [
                      _modernTile(
                        icon: Icons.lock_reset_rounded,
                        label: 'Đổi mật khẩu',
                        value: '',
                        showChevron: true,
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
                      _divider(),
                      _modernTile(
                        icon: Icons.logout_rounded,
                        label: 'Đăng xuất',
                        value: '',
                        showChevron: false,
                        isDestructive: true,
                        onTap: _logout,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
    );
  }

  Widget _section(String title, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Row(
        children: [
          Icon(icon, color: cs.primary, size: 22),
          const SizedBox(width: 10),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 17,
              color: cs.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ),
    );
  }

  Widget _modernCard({required Widget child}) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: child,
    );
  }

  Widget _modernTile({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    bool showChevron = true,
    bool isDestructive = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDestructive ? cs.errorContainer : cs.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: isDestructive ? cs.onErrorContainer : cs.onPrimaryContainer,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: isDestructive ? cs.error : cs.onSurface,
                      ),
                    ),
                    if (value.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        value,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showChevron)
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider() {
    final cs = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 1,
      color: cs.outlineVariant.withOpacity(0.3),
      indent: 16,
      endIndent: 16,
    );
  }

  Widget _timeTile(BuildContext context, String label, TimeOfDay v, ValueChanged<TimeOfDay> onPick) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.5),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: v);
            if (t != null) onPick(t);
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.access_time_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Text(
                      v.format(context),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<String?> _prompt(String title, String initial, {TextInputType? keyboard}) async {
    final ctrl = TextEditingController(text: initial);
    final cs = Theme.of(context).colorScheme;
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: keyboard,
          autofocus: true,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: cs.surfaceContainerHighest.withOpacity(0.3),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Future<String?> _promptMultiLine(String title, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final cs = Theme.of(context).colorScheme;
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: ctrl,
            maxLines: 5,
            autofocus: true,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: cs.surfaceContainerHighest.withOpacity(0.3),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  String _formatReviewDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    
    if (diff.inDays == 0) {
      if (diff.inHours == 0) {
        if (diff.inMinutes == 0) {
          return 'Vừa xong';
        }
        return '${diff.inMinutes} phút trước';
      }
      return '${diff.inHours} giờ trước';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} ngày trước';
    } else if (diff.inDays < 30) {
      final weeks = (diff.inDays / 7).floor();
      return '$weeks tuần trước';
    } else if (diff.inDays < 365) {
      final months = (diff.inDays / 30).floor();
      return '$months tháng trước';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }


  Future<String?> _pickBank() async {
    String current = _bank.isEmpty ? _banks.first : _bank;
    final cs = Theme.of(context).colorScheme;
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Chọn ngân hàng'),
        content: SizedBox(
          width: 380,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: _banks.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: cs.outlineVariant.withOpacity(0.3),
            ),
            itemBuilder: (_, i) {
              final b = _banks[i];
              final selected = b == current;
              return ListTile(
                title: Text(
                  b.toUpperCase(),
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                trailing: selected
                    ? Icon(Icons.check_circle_rounded, color: cs.primary)
                    : null,
                onTap: () => Navigator.pop(context, b),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          )
        ],
      ),
    );
  }
}
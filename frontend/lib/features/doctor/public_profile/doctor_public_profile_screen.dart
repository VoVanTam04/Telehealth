import 'package:flutter/material.dart';
import '../../../services/doctor_service.dart';
import '../../../services/review_service.dart';
import '../../../app_config.dart';
import '../../../utils/initials.dart';
import '../../../widgets/safe_avatar.dart';

class DoctorPublicProfileScreen extends StatefulWidget {
  final int doctorId;
  const DoctorPublicProfileScreen({super.key, required this.doctorId});

  @override
  State<DoctorPublicProfileScreen> createState() => _DoctorPublicProfileScreenState();
}

class _DoctorPublicProfileScreenState extends State<DoctorPublicProfileScreen> {
  final _doctorService = DoctorService();
  final _reviewService = ReviewService();
  DoctorBrief? _doctor;
  List<Review> _reviews = [];
  bool _loading = true;
  String _apiBase = '';
  String _baseUrl = ''; // Base URL không có /api (cho avatar)

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);
    try {
      _apiBase = await AppConfig.apiBase();
      _baseUrl = await AppConfig.socketBase(); // Cho avatar (không có /api)
      final doctor = await _doctorService.getDoctorWithStats(widget.doctorId);
      final reviews = await _reviewService.getDoctorReviews(widget.doctorId, limit: 10);
      if (!mounted) return;
      setState(() {
        _doctor = doctor;
        _reviews = reviews;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không tải được hồ sơ: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    
    if (_loading) {
      return Scaffold(
        backgroundColor: cs.surface,
        appBar: AppBar(title: const Text('Hồ sơ bác sĩ')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_doctor == null) {
      return Scaffold(
        backgroundColor: cs.surface,
        appBar: AppBar(title: const Text('Hồ sơ bác sĩ')),
        body: const Center(child: Text('Không tìm thấy bác sĩ')),
      );
    }

    final doctor = _doctor!;
    final avatarUrl = (doctor.avatar != null && doctor.avatar!.isNotEmpty)
        ? (doctor.avatar!.startsWith('http')
            ? doctor.avatar!
            : '$_baseUrl${doctor.avatar!.startsWith('/') ? doctor.avatar! : '/${doctor.avatar!}'}')
        : null;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text('Hồ sơ bác sĩ', style: TextStyle(fontWeight: FontWeight.w700)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header với avatar và thông tin cơ bản
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [cs.primaryContainer, cs.secondaryContainer],
                ),
              ),
              child: Column(
                children: [
                  SafeAvatar(
                    avatarUrl: avatarUrl,
                    name: doctor.name,
                    radius: 50,
                    backgroundColor: Colors.white,
                    textColor: cs.primary,
                    maxInitials: 2,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    doctor.name,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: cs.onSurface,
                    ),
                  ),
                  if (doctor.specialty != null && doctor.specialty!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      doctor.specialty!,
                      style: TextStyle(
                        fontSize: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  // Rating và stats
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (doctor.averageRating != null && doctor.averageRating! > 0) ...[
                        Icon(Icons.star_rounded, color: Colors.amber, size: 24),
                        const SizedBox(width: 8),
                        Text(
                          '${doctor.averageRating!.toStringAsFixed(1)}',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface,
                          ),
                        ),
                        if (doctor.totalReviews != null && doctor.totalReviews! > 0) ...[
                          const SizedBox(width: 4),
                          Text(
                            '(${doctor.totalReviews})',
                            style: TextStyle(
                              fontSize: 16,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ] else ...[
                        Icon(Icons.star_outline_rounded, color: cs.onSurfaceVariant, size: 24),
                        const SizedBox(width: 8),
                        Text(
                          'Chưa có đánh giá',
                          style: TextStyle(
                            fontSize: 16,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (doctor.completedAppointments != null && doctor.completedAppointments! > 0) ...[
                        const SizedBox(width: 24),
                        Icon(Icons.medical_services_rounded, color: cs.primary, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          '${doctor.completedAppointments} lượt khám',
                          style: TextStyle(
                            fontSize: 14,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Giới thiệu
                  if (doctor.bio != null && doctor.bio!.isNotEmpty) ...[
                    _buildSection(
                      'Giới thiệu',
                      Icons.person_outline_rounded,
                      cs,
                      child: Text(
                        doctor.bio!,
                        style: TextStyle(
                          fontSize: 15,
                          color: cs.onSurface,
                          height: 1.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Thông tin chuyên môn
                  _buildSection(
                    'Thông tin chuyên môn',
                    Icons.medical_information_rounded,
                    cs,
                    child: Column(
                      children: [
                        if (doctor.experienceYears != null && doctor.experienceYears! > 0)
                          _buildInfoRow(
                            Icons.work_outline_rounded,
                            'Kinh nghiệm',
                            '${doctor.experienceYears} năm',
                            cs,
                          ),
                        if (doctor.qualifications != null && doctor.qualifications!.isNotEmpty) ...[
                          if (doctor.experienceYears != null && doctor.experienceYears! > 0)
                            const SizedBox(height: 12),
                          _buildInfoRow(
                            Icons.school_outlined,
                            'Bằng cấp',
                            doctor.qualifications!,
                            cs,
                          ),
                        ],
                        if (doctor.city != null && doctor.city!.isNotEmpty) ...[
                          if ((doctor.experienceYears != null && doctor.experienceYears! > 0) ||
                              (doctor.qualifications != null && doctor.qualifications!.isNotEmpty))
                            const SizedBox(height: 12),
                          _buildInfoRow(
                            Icons.location_city_outlined,
                            'Thành phố',
                            doctor.city!,
                            cs,
                          ),
                        ],
                        if (doctor.fee != null && doctor.fee! > 0) ...[
                          if (doctor.experienceYears != null ||
                              doctor.qualifications != null ||
                              (doctor.city != null && doctor.city!.isNotEmpty))
                            const SizedBox(height: 12),
                          _buildInfoRow(
                            Icons.payments_outlined,
                            'Phí khám',
                            '${doctor.fee!.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} đ',
                            cs,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Đánh giá
                  if (_reviews.isNotEmpty) ...[
                    _buildSection(
                      'Đánh giá (${_reviews.length})',
                      Icons.star_outline_rounded,
                      cs,
                      child: Column(
                        children: _reviews.map((review) => _buildReviewCard(review, cs)).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, IconData icon, ColorScheme cs, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: cs.onPrimaryContainer, size: 22),
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value, ColorScheme cs) {
    return Row(
      children: [
        Icon(icon, size: 20, color: cs.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReviewCard(Review review, ColorScheme cs) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stars
          Row(
            children: List.generate(5, (i) {
              return Icon(
                i < review.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                color: Colors.amber,
                size: 18,
              );
            }),
          ),
          if (review.comment != null && review.comment!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              review.comment!,
              style: TextStyle(
                fontSize: 14,
                color: cs.onSurface,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    // Hiển thị ngày giờ cụ thể: "10:46 ngày 15/01/2024"
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;
    return '$hour:$minute ngày $day/$month/$year';
  }
}

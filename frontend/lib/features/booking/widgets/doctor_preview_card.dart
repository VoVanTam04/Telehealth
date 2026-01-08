import 'package:flutter/material.dart';
import '../../../utils/initials.dart';
import '../../../utils/format.dart';
import '../../../services/doctor_service.dart';
import '../../../app_config.dart';
import '../../../widgets/safe_avatar.dart';

class DoctorPreviewCard extends StatelessWidget {
  final DoctorBrief doctor;
  final VoidCallback? onViewProfile;

  const DoctorPreviewCard({
    required this.doctor,
    this.onViewProfile,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _getAvatarUrl(),
      builder: (context, snapshot) {
        final avatarUrl = snapshot.data;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF0EA5E9).withOpacity(0.1),
                const Color(0xFF06B6D4).withOpacity(0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF0EA5E9).withOpacity(0.2),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  SafeAvatar(
                    avatarUrl: avatarUrl,
                    name: doctor.name,
                    radius: 28,
                    backgroundColor: const Color(0xFF0EA5E9),
                    textColor: Colors.white,
                    maxInitials: 2,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                doctor.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            if (doctor.averageRating != null && doctor.averageRating! > 0) ...[
                              Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                              const SizedBox(width: 4),
                              Text(
                                doctor.averageRating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (doctor.totalReviews != null && doctor.totalReviews! > 0) ...[
                                const SizedBox(width: 4),
                                Text(
                                  '(${doctor.totalReviews})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (doctor.specialty != null && doctor.specialty!.isNotEmpty)
                          Text(
                            doctor.specialty!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        if (doctor.completedAppointments != null && doctor.completedAppointments! > 0) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.medical_services_rounded, size: 14, color: Color(0xFF64748B)),
                              const SizedBox(width: 4),
                              Text(
                                '${doctor.completedAppointments} lượt khám',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.payments_rounded, color: Color(0xFF10B981), size: 18),
                          const SizedBox(width: 6),
                          Text(
                            '${formatThousands(doctor.fee ?? 0)} đ',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (onViewProfile != null) ...[
                    const SizedBox(width: 12),
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: onViewProfile,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.person_outline_rounded, color: Colors.white, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  'Xem hồ sơ',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<String?> _getAvatarUrl() async {
    if (doctor.avatar == null || doctor.avatar!.isEmpty) return null;
    final base = await AppConfig.socketBase(); // Avatar không đi qua /api
    if (doctor.avatar!.startsWith('http')) return doctor.avatar;
    return '$base${doctor.avatar!.startsWith('/') ? doctor.avatar : '/${doctor.avatar}'}';
  }
}

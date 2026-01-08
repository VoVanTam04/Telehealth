import 'package:flutter/material.dart';
import '../../../utils/initials.dart';
import '../../../utils/format.dart';
import '../../../services/doctor_service.dart';
import '../../../app_config.dart';
import '../../../widgets/safe_avatar.dart';

class DoctorDropdownItem extends StatelessWidget {
  final DoctorBrief doctor;
  final String? avatarUrl;

  const DoctorDropdownItem({required this.doctor}) : avatarUrl = null;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _getAvatarUrl(),
      builder: (context, snapshot) {
        final url = snapshot.data;
        return Row(
          children: [
            SafeAvatar(
              avatarUrl: url,
              name: doctor.name,
              radius: 20,
              backgroundColor: const Color(0xFF0EA5E9),
              textColor: Colors.white,
              maxInitials: 1,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          doctor.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (doctor.averageRating != null && doctor.averageRating! > 0) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                        const SizedBox(width: 2),
                        Text(
                          doctor.averageRating!.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${doctor.specialty ?? ''} • ${formatThousands(doctor.fee ?? 0)} đ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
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

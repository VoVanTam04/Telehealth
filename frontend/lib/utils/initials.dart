// lib/utils/initials.dart
import 'package:characters/characters.dart';

/// Trả về chữ cái đại diện an toàn (hỗ trợ tên có emoji, chữ có dấu).
/// max = 1 (lấy 1 ký tự) hoặc 2 (lấy chữ đầu & cuối).
String safeInitials(String? fullName, {int max = 2}) {
  final name = (fullName ?? '').trim();
  if (name.isEmpty) return '';

  final parts = name.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return '';

  final picks = <String>[];
  final candidates = <String>[
    parts.first,
    if (parts.length > 1) parts.last,
  ];

  for (final word in candidates) {
    final ch = word.characters.isEmpty ? '' : word.characters.first.toUpperCase();
    if (ch.isNotEmpty) picks.add(ch);
    if (picks.length >= max) break;
  }
  return picks.join();
}

class UserProfile {
  final String id;
  final String name;
  final String role;
  final String email;
  final String? avatar;

  const UserProfile({
    required this.id,
    required this.name,
    required this.role,
    required this.email,
    this.avatar,
  });

  /// ✅ Tolerant parser: chấp nhận nhiều tên field từ BE khác nhau
  factory UserProfile.fromJson(Map<String, dynamic> m) {
    String _pick(List keys, {String def = ''}) {
      for (final k in keys) {
        final v = m[k];
        if (v != null) return v.toString();
      }
      return def;
    }

    String? _pickOpt(List keys) {
      for (final k in keys) {
        final v = m[k];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
      return null;
    }

    final id    = _pick(['id', 'userId', 'uid']);
    final name  = _pick(['name', 'fullName', 'displayName'], def: 'Người dùng');
    final role  = _pick(['role', 'type', 'userRole'], def: 'patient').toLowerCase();
    final email = _pick(['email', 'mail', 'username'], def: '');
    final avatar = _pickOpt(['avatar', 'avatarUrl', 'photo', 'photoUrl', 'image', 'imageUrl']);

    return UserProfile(
      id: id,
      name: name,
      role: role,
      email: email,
      avatar: avatar,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'email': email,
        if (avatar != null) 'avatar': avatar,
      };

  /// tiện cho UI
  bool get isDoctor => role == 'doctor';
  bool get isPatient => role == 'patient';

  UserProfile copyWith({
    String? id,
    String? name,
    String? role,
    String? email,
    String? avatar, // pass null để xoá avatar
  }) {
    return UserProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      email: email ?? this.email,
      avatar: avatar == null ? this.avatar : avatar,
    );
    // lưu ý: nếu muốn phân biệt "không đổi" vs "set null", có thể dùng Optional<T>
  }
}

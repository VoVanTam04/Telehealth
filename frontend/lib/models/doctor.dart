// lib/models/doctor.dart
class Doctor {
  final String id;
  final String name;
  final String specialty;
  final int fee;          // VND - phí khám cơ bản

  // Thông tin thanh toán
  final String? bank;     // tên ngân hàng đã normalize, ví dụ: 'tpbank', 'vietcombank' (fallback)
  final String? bankBin;  // BIN 6 số ưu tiên cho VietQR, ví dụ: '970423'
  final String account;   // số tài khoản dạng string (giữ được leading zero)
  final String city;      // ≤ 15 ký tự, ví dụ: 'TP HCM', 'Hanoi'

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.fee,
    required this.account,
    this.bank,
    this.bankBin,
    this.city = 'TP HCM',
  });

  Doctor copyWith({
    String? id,
    String? name,
    String? specialty,
    int? fee,
    String? bank,
    String? bankBin,
    String? account,
    String? city,
  }) {
    return Doctor(
      id: id ?? this.id,
      name: name ?? this.name,
      specialty: specialty ?? this.specialty,
      fee: fee ?? this.fee,
      bank: bank ?? this.bank,
      bankBin: bankBin ?? this.bankBin,
      account: account ?? this.account,
      city: city ?? this.city,
    );
  }

  /// Tạo từ JSON backend (khớp các field bạn đang trả trong findMine)
  factory Doctor.fromJson(Map<String, dynamic> j) {
    return Doctor(
      id: (j['id'] ?? j['doctorId'] ?? '').toString(),
      name: (j['doctorName'] ?? j['name'] ?? '').toString(),
      specialty: (j['doctorSpecialty'] ?? j['specialty'] ?? '').toString(),
      fee: _safeInt(j['doctorFee'], 0),
      bank: j['doctorBank']?.toString(),
      bankBin: j['bankBin']?.toString(), // ✅ ưu tiên dùng ở FE
      account: (j['doctorBankAccount'] ?? '').toString(),
      city: (j['doctorCity'] ?? j['city'] ?? 'TP HCM').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'specialty': specialty,
        'fee': fee,
        'bank': bank,
        'bankBin': bankBin,
        'account': account,
        'city': city,
      };

  /// Chỉ giữ ký tự số để dùng cho QR; KHÔNG bắt buộc sử dụng nếu bạn muốn hiển thị nguyên gốc
  String get sanitizedAccount =>
      account.replaceAll(RegExp(r'[^0-9]'), '').trim();

  static int _safeInt(dynamic v, [int fallback = 0]) {
    if (v == null) return fallback;
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
    }
}

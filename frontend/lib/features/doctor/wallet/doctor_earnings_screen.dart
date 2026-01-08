import 'package:flutter/material.dart';
import '../../../models/user_profile.dart';
import '../../../services/earnings_service.dart';

enum PayoutStatus { paid, pending, refunded }

class PayoutItem {
  final DateTime date;
  final int amountVnd;
  final PayoutStatus status;
  final String patient;
  const PayoutItem({
    required this.date,
    required this.amountVnd,
    required this.status,
    required this.patient,
  });
}

class DoctorEarningsScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorEarningsScreen({super.key, required this.user});

  @override
  State<DoctorEarningsScreen> createState() => _DoctorEarningsScreenState();
}

class _DoctorEarningsScreenState extends State<DoctorEarningsScreen> {
  bool _loading = true;

  // Số liệu từ BE
  int _totalMonthVnd = 0;
  int _completedCount = 0;
  int _pendingCount = 0;
  List<PayoutItem> _payouts = const [];

  // khoảng thời gian (mặc định: tháng hiện tại)
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, 1);
    _to = DateTime(now.year, now.month + 1, 0); // ngày cuối tháng
    _load();
  }

  Future<void> _load() async {
  setState(() => _loading = true);
  try {
    final doctorId = int.tryParse(widget.user.id.toString()) ?? 0;
    final dto = await EarningsService().getDoctorEarnings(
      doctorId: doctorId,
      from: _from,
      to: _to,
    );

    final payouts = dto.transactions.map((t) {
      final st = switch (t.paymentStatus.toUpperCase()) {
        'PAID' => PayoutStatus.paid,
        'REFUNDED' => PayoutStatus.refunded,
        _ => PayoutStatus.pending,
      };
      return PayoutItem(
        date: t.date,
        amountVnd: t.amount,
        status: st,
        patient: t.patientName,
      );
    }).toList();

    if (!mounted) return;
    setState(() {
      _totalMonthVnd = dto.total;
      _completedCount = dto.completedCount;
      _pendingCount = dto.pendingCount;
      _payouts = payouts;
    });
  } catch (e) {
    if (!mounted) return;
    // log ra console
    debugPrint('[EARNINGS] ERROR: $e');

    // Hiển thị lỗi gọn + gợi ý
    final msg = () {
      final s = e.toString();
      // cố parse url + status nếu là EarningsHttpError
      final m = RegExp(r'EarningsHttpError\((\d*) (.+?)\)').firstMatch(s);
      if (m != null) {
        final code = m.group(1);
        final url = m.group(2);
        return 'Lỗi tải doanh thu (${code?.isEmpty == true ? '???' : code}): $url';
      }
      return 'Không tải được dữ liệu doanh thu';
    }();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );

    // reset dữ liệu
    setState(() {
      _totalMonthVnd = 0;
      _completedCount = 0;
      _pendingCount = 0;
      _payouts = const [];
    });
  } finally {
    if (mounted) setState(() => _loading = false);
  }
}

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text('Doanh thu', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24)),
        elevation: 0,
        scrolledUnderElevation: 1,
        actions: [
          // Cho phép đổi tháng nhanh (tối giản)
          IconButton(
            tooltip: 'Tháng trước',
            onPressed: () {
              setState(() {
                _from = DateTime(_from.year, _from.month - 1, 1);
                _to = DateTime(_from.year, _from.month + 1, 0);
              });
              _load();
            },
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Tháng sau',
            onPressed: () {
              setState(() {
                _from = DateTime(_from.year, _from.month + 1, 1);
                _to = DateTime(_from.year, _from.month + 2, 0);
              });
              _load();
            },
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Main earnings card (dùng số từ BE)
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [cs.primary, cs.secondary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: cs.primary.withOpacity(0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 28),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Tổng doanh thu ${_labelMonth(_from)}',
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '${_fmt(_totalMonthVnd)} đ',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tính theo giao dịch đã thanh toán',
                          style: TextStyle(color: Colors.white.withOpacity(0.9), fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Stats row (BE trả về)
                  Row(
                    children: [
                      Expanded(
                        child: _StatCard(
                          icon: Icons.check_circle_rounded,
                          title: 'Đã khám',
                          value: '$_completedCount ca',
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _StatCard(
                          icon: Icons.pending_actions_rounded,
                          title: 'Chờ thanh toán',
                          value: '$_pendingCount ca',
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Transactions
                  Row(
                    children: [
                      Icon(Icons.receipt_long_rounded, color: cs.primary, size: 22),
                      const SizedBox(width: 10),
                      Text('Giao dịch gần đây',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: cs.onSurface, letterSpacing: -0.3)),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_payouts.isEmpty)
                    _EmptyTransactions(cs: cs)
                  else
                    ..._payouts.map((p) => _TransactionCard(
                          date: _fmtDate(p.date),
                          amount: _fmt(p.amountVnd),
                          status: switch (p.status) {
                            PayoutStatus.paid => 'Đã thanh toán',
                            PayoutStatus.refunded => 'Hoàn tiền',
                            _ => 'Chờ xử lý',
                          },
                          patient: p.patient,
                          isPaid: p.status == PayoutStatus.paid,
                        )),
                  const SizedBox(height: 80),
                ],
              ),
            ),
    );
  }

  // ===== helpers =====
  String _labelMonth(DateTime d) => '${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _fmt(int v) {
    final s = v.toString();
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final r = s.length - i;
      b.write(s[i]);
      if (r > 1 && r % 3 == 1) b.write('.');
    }
    return b.toString();
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color color;
  const _StatCard({required this.icon, required this.title, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withOpacity(0.2), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: color)),
        ],
      ),
    );
  }
}

class _TransactionCard extends StatelessWidget {
  final String date;
  final String amount; // đã format
  final String status;
  final String patient;
  final bool isPaid;

  const _TransactionCard({
    required this.date,
    required this.amount,
    required this.status,
    required this.patient,
    required this.isPaid,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.3), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isPaid ? Colors.green.withOpacity(0.15) : Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(isPaid ? Icons.check_circle_rounded : Icons.schedule_rounded,
                  color: isPaid ? Colors.green : Colors.orange, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(patient, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, size: 12, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(date, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isPaid ? Colors.green.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: isPaid ? Colors.green.withOpacity(0.3) : Colors.orange.withOpacity(0.3)),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isPaid ? Colors.green.shade700 : Colors.orange.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text('$amount đ',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: isPaid ? Colors.green : cs.onSurface,
                )),
          ],
        ),
      ),
    );
  }
}

class _EmptyTransactions extends StatelessWidget {
  final ColorScheme cs;
  const _EmptyTransactions({required this.cs});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: cs.primaryContainer.withOpacity(0.3), shape: BoxShape.circle),
              child: Icon(Icons.receipt_rounded, size: 64, color: cs.primary),
            ),
            const SizedBox(height: 20),
            Text('Chưa có giao dịch',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: cs.onSurface)),
            const SizedBox(height: 8),
            Text('Các giao dịch của bạn sẽ xuất hiện ở đây',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

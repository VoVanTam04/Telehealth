import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/user_profile.dart';
import '../../../models/appointment.dart';
import '../../../services/appointment_service.dart';
import '../appointments/doctor_appointment_detail_screen.dart';

class DoctorHistoryScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorHistoryScreen({super.key, required this.user});

  @override
  State<DoctorHistoryScreen> createState() => _DoctorHistoryScreenState();
}

class _DoctorHistoryScreenState extends State<DoctorHistoryScreen> {
  final List<Appointment> _items = [];
  bool _loading = false;
  DateTime? _fromDate;
  DateTime? _toDate;
  int _page = 1;
  int _totalPages = 1;
  bool _hasMore = true;

  int get _doctorId => int.tryParse(widget.user.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    if (reset) {
      _page = 1;
      _items.clear();
      _hasMore = true;
    }
    if (!_hasMore && !reset) return;

    setState(() => _loading = true);
    try {
      final response = await AppointmentService().getHistory(
        role: 'doctor',
        userId: _doctorId,
        fromDate: _fromDate,
        toDate: _toDate,
        page: _page,
        limit: 50,
      );

      if (!mounted) return;
      setState(() {
        if (reset) {
          _items.clear();
        }
        _items.addAll(response.items);
        _totalPages = response.totalPages;
        _hasMore = _page < _totalPages;
        _page++;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không tải được lịch sử: $e')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _fromDate != null && _toDate != null
          ? DateTimeRange(start: _fromDate!, end: _toDate!)
          : null,
      locale: const Locale('vi', 'VN'),
    );

    if (picked != null) {
      setState(() {
        _fromDate = DateTime(picked.start.year, picked.start.month, picked.start.day);
        _toDate = DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59, 59);
      });
      _load(reset: true);
    }
  }

  void _clearDateFilter() {
    setState(() {
      _fromDate = null;
      _toDate = null;
    });
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text(
          'Lịch sử khám',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
        ),
        centerTitle: false,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_alt_rounded),
            onPressed: _selectDateRange,
            tooltip: 'Lọc theo ngày',
          ),
          if (_fromDate != null || _toDate != null)
            IconButton(
              icon: const Icon(Icons.clear_rounded),
              onPressed: _clearDateFilter,
              tooltip: 'Xóa bộ lọc',
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : () => _load(reset: true),
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: Column(
        children: [
          // Date filter info
          if (_fromDate != null || _toDate != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: cs.primaryContainer.withOpacity(0.3),
              child: Row(
                children: [
                  Icon(Icons.date_range_rounded, size: 16, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _fromDate != null && _toDate != null
                          ? 'Từ ${DateFormat('dd/MM/yyyy').format(_fromDate!)} đến ${DateFormat('dd/MM/yyyy').format(_toDate!)}'
                          : _fromDate != null
                              ? 'Từ ${DateFormat('dd/MM/yyyy').format(_fromDate!)}'
                              : 'Đến ${DateFormat('dd/MM/yyyy').format(_toDate!)}',
                      style: TextStyle(fontSize: 12, color: cs.primary),
                    ),
                  ),
                ],
              ),
            ),
          // List
          Expanded(
            child: _loading && _items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history_rounded, size: 64, color: cs.outline),
                            const SizedBox(height: 16),
                            Text(
                              'Chưa có lịch sử khám',
                              style: TextStyle(color: cs.outline, fontSize: 16),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _load(reset: true),
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _items.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _items.length) {
                              if (_hasMore && !_loading) {
                                _load();
                                return const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(16),
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            }
                            final appt = _items[index];
                            return _HistoryCard(
                              appointment: appt,
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DoctorAppointmentDetailScreen(
                                      appointmentId: int.tryParse(appt.id) ?? 0,
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onTap;

  const _HistoryCard({
    required this.appointment,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bệnh nhân',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Icons.access_time_rounded, size: 14, color: cs.outline),
                            const SizedBox(width: 4),
                            Text(
                              dateFormat.format(appointment.time),
                              style: TextStyle(fontSize: 12, color: cs.outline),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded, size: 16, color: Colors.green),
                        const SizedBox(width: 4),
                        Text(
                          'Đã hoàn thành',
                          style: TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (appointment.reason != null && appointment.reason!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Lý do: ${appointment.reason}',
                  style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (appointment.amount != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.payment_rounded, size: 16, color: cs.primary),
                    const SizedBox(width: 4),
                    Text(
                      '${NumberFormat('#,###').format(appointment.amount)} VND',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.primary),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: appointment.paymentStatus == 'PAID'
                            ? Colors.green.withOpacity(0.1)
                            : Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        appointment.paymentStatus == 'PAID' ? 'Đã TT' : 'Chưa TT',
                        style: TextStyle(
                          fontSize: 10,
                          color: appointment.paymentStatus == 'PAID' ? Colors.green : Colors.orange,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


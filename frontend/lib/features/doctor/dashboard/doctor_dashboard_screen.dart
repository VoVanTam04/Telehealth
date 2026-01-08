import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../models/user_profile.dart';
import '../../../services/dashboard_service.dart';
import '../../../services/earnings_service.dart';
import '../../../services/session_service.dart';
import '../../../utils/format.dart';

class DoctorDashboardScreen extends StatefulWidget {
  final UserProfile user;
  const DoctorDashboardScreen({super.key, required this.user});

  @override
  State<DoctorDashboardScreen> createState() => _DoctorDashboardScreenState();
}

class _DoctorDashboardScreenState extends State<DoctorDashboardScreen> {
  final DashboardService _dashboardService = DashboardService();
  final EarningsService _earningsService = EarningsService();
  bool _loading = true;
  DashboardStats? _stats;
  DashboardRevenue? _revenue;
  List<TodayScheduleItem> _todaySchedule = [];
  String _chartType = '7days'; // '7days', 'weeks', 'months'
  
  // Earnings data
  int _totalMonthVnd = 0;
  int _completedCount = 0;
  int _pendingCount = 0;
  List<DoctorTransactionDto> _transactions = [];
  late DateTime _earningsFrom;
  late DateTime _earningsTo;

  UserProfile get _currentUser => SessionService.I.user ?? widget.user;
  int get _doctorId => int.tryParse(_currentUser.id.toString()) ?? 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _earningsFrom = DateTime(now.year, now.month, 1);
    _earningsTo = DateTime(now.year, now.month + 1, 0);
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        _dashboardService.getStats(_doctorId),
        _dashboardService.getRevenue(_doctorId),
        _dashboardService.getTodaySchedule(_doctorId),
        _earningsService.getDoctorEarnings(
          doctorId: _doctorId,
          from: _earningsFrom,
          to: _earningsTo,
        ),
      ]);

      if (!mounted) return;
      final earnings = results[3] as DoctorEarningsDto;
      setState(() {
        _stats = results[0] as DashboardStats;
        _revenue = results[1] as DashboardRevenue;
        _todaySchedule = results[2] as List<TodayScheduleItem>;
        _totalMonthVnd = earnings.total;
        _completedCount = earnings.completedCount;
        _pendingCount = earnings.pendingCount;
        _transactions = earnings.transactions;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không tải được dashboard: $e')),
      );
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text(
          'Dashboard',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 24),
        ),
        centerTitle: false,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Tải lại',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 3))
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(
                slivers: [
                  // Stats Cards
                  if (_stats != null) _buildStatsCards(cs, _stats!),

                  // Charts Section
                  if (_revenue != null) _buildChartsSection(cs, _revenue!),

                  // Earnings Section
                  _buildEarningsSection(cs),

                  // Today's Schedule
                  _buildTodaySchedule(cs),

                  const SliverPadding(padding: EdgeInsets.only(bottom: 80)),
                ],
              ),
            ),
    );
  }

  Widget _buildStatsCards(ColorScheme cs, DashboardStats stats) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Today Stats
            _buildStatCard(
              cs,
              title: 'Hôm nay',
              appointments: stats.today.appointments,
              revenue: stats.today.revenue,
              color: cs.primary,
            ),
            const SizedBox(height: 12),

            // This Week Stats
            Row(
              children: [
                Expanded(
                  child: _buildStatCard(
                    cs,
                    title: 'Tuần này',
                    appointments: stats.thisWeek.appointments,
                    revenue: stats.thisWeek.revenue,
                    color: Colors.blue,
                    compact: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildStatCard(
                    cs,
                    title: 'Tháng này',
                    appointments: stats.thisMonth.appointments,
                    revenue: stats.thisMonth.revenue,
                    color: Colors.green,
                    compact: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Total Stats
            _buildStatCard(
              cs,
              title: 'Tổng cộng',
              appointments: stats.total.appointments,
              revenue: stats.total.revenue,
              color: Colors.orange,
            ),
            const SizedBox(height: 20),

            // Alerts
            if (stats.alerts.pendingApprovals > 0 ||
                stats.alerts.pendingPayments > 0 ||
                stats.alerts.upcomingIn30Min > 0)
              _buildAlertsCard(cs, stats.alerts),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(
    ColorScheme cs, {
    required String title,
    required int appointments,
    required int revenue,
    required Color color,
    bool compact = false,
  }) {
    return Container(
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: compact ? 13 : 15,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$appointments',
                    style: TextStyle(
                      fontSize: compact ? 20 : 28,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text(
                    'Ca khám',
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCurrency(revenue),
                    style: TextStyle(
                      fontSize: compact ? 16 : 20,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  Text(
                    'Doanh thu',
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAlertsCard(ColorScheme cs, AlertsStats alerts) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.orange.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.notifications_active_rounded,
                  color: Colors.orange, size: 20),
              const SizedBox(width: 8),
              Text(
                'Thông báo quan trọng',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (alerts.pendingApprovals > 0)
            _buildAlertItem(
              cs,
              'Lịch hẹn chờ duyệt',
              '${alerts.pendingApprovals}',
              Icons.pending_actions_rounded,
            ),
          if (alerts.pendingPayments > 0)
            _buildAlertItem(
              cs,
              'Giao dịch chờ thanh toán',
              '${alerts.pendingPayments}',
              Icons.payment_rounded,
            ),
          if (alerts.upcomingIn30Min > 0)
            _buildAlertItem(
              cs,
              'Lịch sắp đến (30 phút)',
              '${alerts.upcomingIn30Min}',
              Icons.access_time_rounded,
            ),
        ],
      ),
    );
  }

  Widget _buildAlertItem(
    ColorScheme cs,
    String label,
    String value,
    IconData icon,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: cs.onSurface),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.orange,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartsSection(ColorScheme cs, DashboardRevenue revenue) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Text(
              'Doanh thu',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 12),

            // Chart Type Selector
            Row(
              children: [
                _buildChartTypeChip(cs, '7days', '7 ngày'),
                const SizedBox(width: 8),
                _buildChartTypeChip(cs, 'weeks', '4 tuần'),
                const SizedBox(width: 8),
                _buildChartTypeChip(cs, 'months', '6 tháng'),
              ],
            ),
            const SizedBox(height: 16),

            // Chart
            Container(
              height: 250,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withOpacity(0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: _buildChart(cs, revenue),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartTypeChip(ColorScheme cs, String type, String label) {
    final selected = _chartType == type;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (value) {
        setState(() => _chartType = type);
      },
      selectedColor: cs.primaryContainer,
      checkmarkColor: cs.onPrimaryContainer,
    );
  }

  Widget _buildChart(ColorScheme cs, DashboardRevenue revenue) {
    List<RevenueDataPoint> data;
    switch (_chartType) {
      case 'weeks':
        data = revenue.byWeek;
        break;
      case 'months':
        data = revenue.byMonth;
        break;
      default:
        data = revenue.last7Days;
    }

    if (data.isEmpty) {
      return Center(
        child: Text(
          'Chưa có dữ liệu',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
      );
    }

    final maxRevenue = data.map((e) => e.revenue).reduce((a, b) => a > b ? a : b);
    final maxY = maxRevenue > 0 ? (maxRevenue * 1.2).round() : 100;

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 5,
          getDrawingHorizontalLine: (value) {
            return FlLine(
              color: cs.outlineVariant.withOpacity(0.3),
              strokeWidth: 1,
            );
          },
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              getTitlesWidget: (value, meta) {
                return Text(
                  formatCurrency(value.toInt()),
                  style: TextStyle(
                    fontSize: 10,
                    color: cs.onSurfaceVariant,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              getTitlesWidget: (value, meta) {
                if (value.toInt() >= 0 && value.toInt() < data.length) {
                  final date = data[value.toInt()].date;
                  // Format date based on chart type
                  String label;
                  if (_chartType == 'months') {
                    label = date;
                  } else if (_chartType == 'weeks') {
                    label = date;
                  } else {
                    // Last 7 days - show day name
                    try {
                      final dateObj = DateTime.parse(date);
                      label = DateFormat('E', 'vi').format(dateObj);
                    } catch (_) {
                      label = date;
                    }
                  }
                  return Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      color: cs.onSurfaceVariant,
                    ),
                  );
                }
                return const Text('');
              },
            ),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: cs.outlineVariant.withOpacity(0.3)),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: data.asMap().entries.map((e) {
              return FlSpot(e.key.toDouble(), e.value.revenue.toDouble());
            }).toList(),
            isCurved: true,
            color: cs.primary,
            barWidth: 3,
            dotData: FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: cs.primary.withOpacity(0.1),
            ),
          ),
        ],
        minY: 0,
        maxY: maxY.toDouble(),
      ),
    );
  }

  Widget _buildTodaySchedule(ColorScheme cs) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lịch hôm nay',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            if (_todaySchedule.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.event_busy_rounded,
                          size: 48, color: cs.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text(
                        'Không có lịch hôm nay',
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._todaySchedule.map((item) => _buildScheduleItem(cs, item)),
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleItem(ColorScheme cs, TodayScheduleItem item) {
    final timeStr = DateFormat('HH:mm').format(item.appointmentTime);
    final isUpcoming = item.appointmentTime.isAfter(DateTime.now()) &&
        item.appointmentTime.difference(DateTime.now()).inMinutes <= 30;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isUpcoming
            ? Colors.orange.withOpacity(0.1)
            : cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isUpcoming
              ? Colors.orange.withOpacity(0.3)
              : cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 70,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                timeStr,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: cs.onPrimaryContainer,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.visible,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.reason ?? 'Không có lý do',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getStatusColor(item.status).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _getStatusLabel(item.status),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _getStatusColor(item.status),
                        ),
                      ),
                    ),
                    if (item.paymentStatus == 'PAID') ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Đã TT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.green,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (item.amount != null)
            Text(
              formatCurrency(item.amount!),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'CONFIRMED':
        return Colors.blue;
      case 'PENDING':
        return Colors.orange;
      case 'COMPLETED':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'CONFIRMED':
        return 'Đã xác nhận';
      case 'PENDING':
        return 'Chờ xác nhận';
      case 'COMPLETED':
        return 'Đã hoàn thành';
      default:
        return status;
    }
  }

  Widget _buildEarningsSection(ColorScheme cs) {
    return SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.account_balance_wallet_rounded, color: cs.primary, size: 24),
                const SizedBox(width: 8),
                Text(
                  'Doanh thu ${_labelMonth(_earningsFrom)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const Spacer(),
                // Month navigation
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () {
                    setState(() {
                      _earningsFrom = DateTime(_earningsFrom.year, _earningsFrom.month - 1, 1);
                      _earningsTo = DateTime(_earningsFrom.year, _earningsFrom.month + 1, 0);
                    });
                    _load();
                  },
                  tooltip: 'Tháng trước',
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () {
                    setState(() {
                      _earningsFrom = DateTime(_earningsFrom.year, _earningsFrom.month + 1, 1);
                      _earningsTo = DateTime(_earningsFrom.year, _earningsFrom.month + 2, 0);
                    });
                    _load();
                  },
                  tooltip: 'Tháng sau',
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Total Revenue Card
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
                        child: const Icon(Icons.account_balance_wallet_rounded,
                            color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Tổng doanh thu',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    formatCurrency(_totalMonthVnd),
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
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Stats Row
            Row(
              children: [
                Expanded(
                  child: _buildEarningsStatCard(
                    cs,
                    icon: Icons.check_circle_rounded,
                    title: 'Đã khám',
                    value: '$_completedCount ca',
                    color: Colors.green,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildEarningsStatCard(
                    cs,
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
                Text(
                  'Giao dịch gần đây',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: cs.onSurface,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_transactions.isEmpty)
              _buildEmptyTransactions(cs)
            else
              ..._transactions.map((t) => _buildTransactionCard(cs, t)),
          ],
        ),
      ),
    );
  }

  Widget _buildEarningsStatCard(
    ColorScheme cs, {
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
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
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 20,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard(ColorScheme cs, DoctorTransactionDto transaction) {
    final isPaid = transaction.paymentStatus.toUpperCase() == 'PAID';
    final dateStr = DateFormat('dd/MM/yyyy').format(transaction.date);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.3),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: cs.outlineVariant.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isPaid
                    ? Colors.green.withOpacity(0.15)
                    : Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                isPaid ? Icons.check_circle_rounded : Icons.schedule_rounded,
                color: isPaid ? Colors.green : Colors.orange,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.patientName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 12, color: cs.onSurfaceVariant),
                          const SizedBox(width: 4),
                          Text(
                            dateStr,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isPaid
                              ? Colors.green.withOpacity(0.1)
                              : Colors.orange.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isPaid
                                ? Colors.green.withOpacity(0.3)
                                : Colors.orange.withOpacity(0.3),
                          ),
                        ),
                        child: Text(
                          isPaid ? 'Đã thanh toán' : 'Chờ xử lý',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isPaid
                                ? Colors.green.shade700
                                : Colors.orange.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                formatCurrency(transaction.amount),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: isPaid ? Colors.green : cs.onSurface,
                ),
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyTransactions(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.receipt_rounded, size: 64, color: cs.primary),
            ),
            const SizedBox(height: 20),
            Text(
              'Chưa có giao dịch',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Các giao dịch của bạn sẽ xuất hiện ở đây',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _labelMonth(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}


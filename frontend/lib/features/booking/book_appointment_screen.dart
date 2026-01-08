import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:intl/intl.dart';

import '../../utils/format.dart';
import '../../services/doctor_service.dart';
import '../../services/appointment_service.dart';
import '../../utils/initials.dart';
import '../doctor/public_profile/doctor_public_profile_screen.dart';
import 'widgets/doctor_search_filter.dart';
import 'widgets/doctor_dropdown_item.dart';
import 'widgets/doctor_preview_card.dart';
import 'package:intl/date_symbol_data_local.dart';

class BookAppointmentScreenNew extends StatefulWidget {
  final int patientId;
  final DoctorBrief? preselectedDoctor;
  final DateTime? preselectedTime;
  final String? preselectedReason;
  final String? preselectedSymptoms;
  final String? preselectedNote;

  const BookAppointmentScreenNew({
    super.key,
    required this.patientId,
    this.preselectedDoctor,
    this.preselectedTime,
    this.preselectedReason,
    this.preselectedSymptoms,
    this.preselectedNote,
  });

  @override
  State<BookAppointmentScreenNew> createState() => _BookAppointmentScreenNewState();
}

class _BookAppointmentScreenNewState extends State<BookAppointmentScreenNew> {
  DoctorBrief? _selected;
  DateTime _time = DateTime.now().add(const Duration(days: 1, hours: 2));

  final _noteCtrl = TextEditingController();
  bool _staticAmount = true;
  final _amountCtrl = TextEditingController(text: '50000');

  bool _loadingDoctors = true;
  final List<DoctorBrief> _doctors = <DoctorBrief>[];
  final List<DoctorBrief> _allDoctors = <DoctorBrief>[]; // Lưu tất cả để filter

  // Filter và search
  String _searchQuery = '';
  String? _filterSpecialty;
  String? _filterCity;
  int? _filterMinFee;
  int? _filterMaxFee;
  final _searchCtrl = TextEditingController();

  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  final Map<DateTime, List<SlotInfo>> _slotsByDay = {};
  final Set<DateTime> _fullyBookedDays = {};
  bool _loadingSlots = false;

  final _reasonCtrl = TextEditingController();
  final _symptomsCtrl = TextEditingController();

  DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    initializeDateFormatting('vi');
    
    // ✅ Điền thông tin từ chatbot nếu có
    if (widget.preselectedTime != null) {
      _time = widget.preselectedTime!;
      _selectedDay = _dayKey(widget.preselectedTime!);
      _focusedDay = widget.preselectedTime!;
    } else {
      _selectedDay = _dayKey(DateTime.now());
    }
    
    if (widget.preselectedReason != null) {
      _reasonCtrl.text = widget.preselectedReason!;
    }
    
    if (widget.preselectedSymptoms != null) {
      _symptomsCtrl.text = widget.preselectedSymptoms!;
    }
    
    if (widget.preselectedNote != null) {
      _noteCtrl.text = widget.preselectedNote!;
    }
    
    _loadDoctors();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _symptomsCtrl.dispose();
    _noteCtrl.dispose();
    _amountCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ================== DATA ==================

  Future<void> _loadDoctors() async {
    setState(() => _loadingDoctors = true);
    try {
      final ds = await DoctorService().listDoctors(
        city: _filterCity,
        specialty: _filterSpecialty,
        searchQuery: _searchQuery.isEmpty ? null : _searchQuery,
        minFee: _filterMinFee,
        maxFee: _filterMaxFee,
      );
      if (!mounted) return;
      setState(() {
        _allDoctors
          ..clear()
          ..addAll(ds);
        _applyFilters();

        if (widget.preselectedDoctor != null) {
          final byId = _doctors.where((x) => x.id == widget.preselectedDoctor!.id);
          _selected = byId.isNotEmpty ? byId.first : (_doctors.isNotEmpty ? _doctors.first : null);
        } else {
          _selected = _doctors.isNotEmpty ? _doctors.first : null;
        }

        if (_selected != null) {
          _amountCtrl.text = ((_selected!.fee ?? 0)).toString();
        }
      });
      
      // ✅ Load slots cho ngày đã chọn (từ chatbot hoặc ngày hiện tại)
      final dayToLoad = widget.preselectedTime != null 
          ? _dayKey(widget.preselectedTime!)
          : (_selectedDay ?? _dayKey(DateTime.now()));
      await _loadSlotsFor(dayToLoad);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không tải được danh sách bác sĩ: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingDoctors = false);
    }
  }

  void _applyFilters() {
    _doctors.clear();
    _doctors.addAll(_allDoctors);
    // Filter đã được xử lý ở backend, chỉ cần apply local nếu cần
  }

  List<String> get _availableSpecialties {
    final specs = _allDoctors
        .map((d) => d.specialty)
        .where((s) => s != null && s.isNotEmpty)
        .toSet()
        .toList();
    specs.sort();
    return specs.cast<String>();
  }

  List<String> get _availableCities {
    final cities = _allDoctors
        .map((d) => d.city)
        .where((c) => c != null && c.isNotEmpty)
        .toSet()
        .toList();
    cities.sort();
    return cities.cast<String>();
  }

  Future<void> _loadSlotsFor(DateTime day) async {
    if (_selected == null) return;
    final key = _dayKey(day);
    if (_slotsByDay.containsKey(key)) return;

    setState(() => _loadingSlots = true);
    try {
      final slots = await AppointmentService().getDoctorSlots(
        doctorId: _selected!.id,
        date: key,
      );
      if (!mounted) return;

      _slotsByDay[key] = slots;
      
      // Kiểm tra xem có slot nào available không
      final hasAvailable = slots.any((s) => s.available);
      if (!hasAvailable && slots.isNotEmpty) {
        _fullyBookedDays.add(key);
        if (_selectedDay != null && _dayKey(_selectedDay!) == key) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Ngày này đã hết lịch trống, vui lòng chọn ngày khác'),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      } else if (slots.isEmpty) {
        _fullyBookedDays.add(key);
      }
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      _slotsByDay[_dayKey(day)] = [];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không tải được slot: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      setState(() {});
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  Future<void> _onDoctorChanged(DoctorBrief? d) async {
    setState(() {
      _selected = d;
      if (_staticAmount && d != null) {
        _amountCtrl.text = (d.fee ?? 0).toString();
      }
      _slotsByDay.clear();
      _fullyBookedDays.clear();
      // ✅ KHÔNG reset _time nếu đã có preselectedTime từ chatbot
      if (widget.preselectedTime == null) {
        _time = DateTime.now().add(const Duration(days: 1, hours: 2));
      }
    });
    await _loadSlotsFor(_selectedDay ?? _dayKey(DateTime.now()));
  }

  // ================== UI ==================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: true,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.9),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Đặt lịch khám bệnh',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Modern gradient header
          Container(
            height: 240,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  const Color(0xFF0EA5E9).withOpacity(0.08),
                  const Color(0xFF06B6D4).withOpacity(0.06),
                ],
              ),
            ),
          ),
          // Decorative circles
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.1),
              ),
            ),
          ),

          if (_loadingDoctors)
            const Center(child: CircularProgressIndicator())
          else
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 120, 20, 120),
              children: [
                const _SectionHeader(
                  icon: Icons.medical_services_rounded,
                  title: 'Chọn bác sĩ',
                  subtitle: 'Chuyên khoa phù hợp & phí dự kiến',
                ),
                const SizedBox(height: 12),
                // Search và Filter
                DoctorSearchAndFilter(
                  searchCtrl: _searchCtrl,
                  searchQuery: _searchQuery,
                  filterSpecialty: _filterSpecialty,
                  filterCity: _filterCity,
                  filterMinFee: _filterMinFee,
                  filterMaxFee: _filterMaxFee,
                  availableSpecialties: _availableSpecialties,
                  availableCities: _availableCities,
                  onSearchChanged: (q) {
                    setState(() => _searchQuery = q);
                    _loadDoctors();
                  },
                  onFilterChanged: (specialty, city, minFee, maxFee) {
                    setState(() {
                      _filterSpecialty = specialty;
                      _filterCity = city;
                      _filterMinFee = minFee;
                      _filterMaxFee = maxFee;
                    });
                    _loadDoctors();
                  },
                ),
                const SizedBox(height: 12),
                _DoctorPicker(
                  doctors: _doctors,
                  selected: _selected,
                  onChanged: (d) async => _onDoctorChanged(d),
                  onViewProfile: (d) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DoctorPublicProfileScreen(doctorId: d.id),
                      ),
                    );
                  },
                ),

                const SizedBox(height: 24),
                const _SectionHeader(
                  icon: Icons.calendar_today_rounded,
                  title: 'Chọn ngày & giờ khám',
                  subtitle: 'Ngày hết lịch sẽ bị khóa',
                ),
                const SizedBox(height: 12),

                // Calendar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withOpacity(0.04),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: TableCalendar(
                      firstDay: _dayKey(DateTime.now()),
                      lastDay: DateTime.utc(2100, 12, 31),
                      focusedDay: _focusedDay,
                      selectedDayPredicate: (day) => 
                          _selectedDay != null && isSameDay(day, _selectedDay),
                      onDaySelected: (selectedDay, focusedDay) async {
                        setState(() {
                          _selectedDay = _dayKey(selectedDay);
                          _focusedDay = focusedDay;
                        });
                        await _loadSlotsFor(selectedDay);
                      },
                      onPageChanged: (focusedDay) {
                        _focusedDay = focusedDay;
                      },
                      enabledDayPredicate: (day) {
                        final k = _dayKey(day);
                        return !_fullyBookedDays.any((d) => isSameDay(d, k));
                      },
                      headerStyle: HeaderStyle(
                        titleCentered: true,
                        formatButtonVisible: false,
                        titleTextStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        leftChevronIcon: const Icon(
                          Icons.chevron_left_rounded,
                          color: Color(0xFF0EA5E9),
                        ),
                        rightChevronIcon: const Icon(
                          Icons.chevron_right_rounded,
                          color: Color(0xFF0EA5E9),
                        ),
                      ),
                      daysOfWeekStyle: const DaysOfWeekStyle(
                        weekendStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFEF4444),
                        ),
                        weekdayStyle: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      calendarStyle: CalendarStyle(
                        todayDecoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        selectedDecoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                          ),
                          shape: BoxShape.circle,
                        ),
                        outsideDaysVisible: false,
                        defaultTextStyle: const TextStyle(fontWeight: FontWeight.w600),
                        weekendTextStyle: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                      calendarBuilders: CalendarBuilders(
                        defaultBuilder: (context, day, _) {
                          final k = _dayKey(day);
                          final isFull = _fullyBookedDays.any((d) => isSameDay(d, k));
                          return Opacity(
                            opacity: isFull ? 0.3 : 1,
                            child: Center(
                              child: Text(
                                '${day.day}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Time slots
                Builder(
                  builder: (context) {
                    final day = _selectedDay ?? _dayKey(DateTime.now());
                    final slots = _slotsByDay[_dayKey(day)] ?? const <SlotInfo>[];

                    // ✅ Nếu có preselectedTime, tự động chọn slot tương ứng khi load xong
                    if (widget.preselectedTime != null && slots.isNotEmpty && !_loadingSlots) {
                      final preselectedKey = _dayKey(widget.preselectedTime!);
                      if (preselectedKey == _dayKey(day)) {
                        // Tìm slot gần nhất với preselectedTime
                        final targetTime = widget.preselectedTime!;
                        SlotInfo? closestSlot;
                        int minDiff = 999999999;
                        for (final slot in slots) {
                          if (slot.available) {
                            final diff = (slot.time.difference(targetTime).abs().inMinutes);
                            if (diff < minDiff) {
                              minDiff = diff;
                              closestSlot = slot;
                            }
                          }
                        }
                        // Nếu tìm thấy slot gần nhất (trong vòng 30 phút), chọn nó
                        if (closestSlot != null && minDiff <= 30) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && _time != closestSlot!.time) {
                              setState(() {
                                _time = closestSlot!.time;
                              });
                            }
                          });
                        }
                      }
                    }

                    if (_loadingSlots && slots.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(40),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Center(
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }
                    
                    if (slots.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                color: Color(0xFFF59E0B),
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Text(
                                'Không có khung giờ trống cho ngày này',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0EA5E9).withOpacity(0.04),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0EA5E9).withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.access_time_rounded,
                                  size: 18,
                                  color: Color(0xFF0EA5E9),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Chọn khung giờ phù hợp',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final slotInfo in slots)
                                _TimeChip(
                                  dt: slotInfo.time,
                                  selected: slotInfo.time.isAtSameMomentAs(_time),
                                  available: slotInfo.available,
                                  booked: slotInfo.booked,
                                  past: slotInfo.past,
                                  onSelected: slotInfo.available
                                      ? () => setState(() => _time = slotInfo.time)
                                      : null,
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 24),

                const _SectionHeader(
                  icon: Icons.description_rounded,
                  title: 'Thông tin khám bệnh',
                  subtitle: 'Giúp bác sĩ hiểu rõ tình trạng của bạn',
                ),
                const SizedBox(height: 12),
                _ModernTextField(
                  controller: _reasonCtrl,
                  label: 'Lý do khám',
                  hint: 'Ví dụ: Đau đầu, ho kéo dài...',
                  icon: Icons.medical_information_rounded,
                  isRequired: true,
                ),
                const SizedBox(height: 12),
                _ModernTextField(
                  controller: _symptomsCtrl,
                  label: 'Triệu chứng',
                  hint: 'Mô tả các triệu chứng bạn đang gặp',
                  icon: Icons.sick_rounded,
                  maxLines: 3,
                ),
                const SizedBox(height: 12),
                _ModernTextField(
                  controller: _noteCtrl,
                  label: 'Ghi chú thêm',
                  hint: 'Thông tin bổ sung (nếu có)',
                  icon: Icons.note_rounded,
                  maxLines: 2,
                ),

                const SizedBox(height: 24),
                const _SectionHeader(
                  icon: Icons.qr_code_2_rounded,
                  title: 'Cấu hình thanh toán',
                  subtitle: 'Chọn phương thức phù hợp',
                ),
                const SizedBox(height: 12),
                _QrConfigCard(
                  staticAmount: _staticAmount,
                  onToggle: (v) => setState(() {
                    _staticAmount = v;
                    if (v && _selected != null) {
                      _amountCtrl.text = (_selected!.fee ?? 0).toString();
                    }
                  }),
                  amountCtrl: _amountCtrl,
                ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SafeArea(
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              gradient: _selected == null
                  ? null
                  : const LinearGradient(
                      colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                    ),
              color: _selected == null ? const Color(0xFFE2E8F0) : null,
              borderRadius: BorderRadius.circular(14),
              boxShadow: _selected == null
                  ? null
                  : [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withOpacity(0.4),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _selected == null ? null : _openConfirmSheet,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.check_circle_rounded,
                      color: _selected == null 
                          ? const Color(0xFF94A3B8) 
                          : Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Xác nhận đặt lịch',
                      style: TextStyle(
                        color: _selected == null 
                            ? const Color(0xFF94A3B8) 
                            : Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ================== CONFIRM SHEET ==================

  String _fmtDateTimeLocal(DateTime dt) {
    final local = dt.toLocal();
    final d = DateFormat('EEE, dd/MM/yyyy', 'vi').format(local);
    final t = DateFormat('HH:mm').format(local);
    return '$t • $d';
  }

  Future<void> _openConfirmSheet() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng nhập lý do khám'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }
    if (_selected == null) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: 20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.fact_check_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text(
                      'Xác nhận thông tin',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _ConfirmRow(
                icon: Icons.person_rounded,
                iconColor: const Color(0xFF8B5CF6),
                label: 'Bác sĩ',
                value: '${_selected!.name} • ${_selected!.specialty ?? ''}',
              ),
              _ConfirmRow(
                icon: Icons.access_time_rounded,
                iconColor: const Color(0xFF0EA5E9),
                label: 'Thời gian khám',
                value: _fmtDateTimeLocal(_time),
              ),
              _ConfirmRow(
                icon: Icons.medical_information_rounded,
                iconColor: const Color(0xFFF59E0B),
                label: 'Lý do khám',
                value: reason,
              ),
              if (_symptomsCtrl.text.trim().isNotEmpty)
                _ConfirmRow(
                  icon: Icons.sick_rounded,
                  iconColor: const Color(0xFFEF4444),
                  label: 'Triệu chứng',
                  value: _symptomsCtrl.text.trim(),
                ),
              if (_noteCtrl.text.trim().isNotEmpty)
                _ConfirmRow(
                  icon: Icons.note_rounded,
                  iconColor: const Color(0xFF64748B),
                  label: 'Ghi chú',
                  value: _noteCtrl.text.trim(),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _ChipInfo(
                    text: _staticAmount ? 'QR cố định' : 'QR động',
                    icon: Icons.qr_code_2_rounded,
                    color: const Color(0xFF0EA5E9),
                  ),
                  const SizedBox(width: 10),
                  _ChipInfo(
                    text: 'Phí: ${formatThousands(int.tryParse(_amountCtrl.text) ?? (_selected!.fee ?? 0))} đ',
                    icon: Icons.payments_rounded,
                    color: const Color(0xFF10B981),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFE2E8F0),
                          width: 1.5,
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(ctx),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.edit_rounded, color: Color(0xFF64748B), size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Chỉnh sửa',
                                style: TextStyle(
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF10B981), Color(0xFF059669)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withOpacity(0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            Navigator.pop(ctx);
                            await _createAppointment();
                          },
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Xác nhận',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ================== ACTIONS ==================

  Future<void> _createAppointment() async {
    if (_selected == null) return;

    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng nhập lý do khám'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      return;
    }

    try {
      // Convert local time sang UTC để gửi lên backend
      // _time là local time từ slot đã được parse và convert sang local
      final appointmentTimeUtc = _time.toUtc();
      
      // ignore: avoid_print
      print('[BookAppointment] Creating appointment');
      // ignore: avoid_print
      print('[BookAppointment] Selected local time: ${_time.toIso8601String()}');
      // ignore: avoid_print
      print('[BookAppointment] Sending UTC time: ${appointmentTimeUtc.toIso8601String()}');
      // ignore: avoid_print
      print('[BookAppointment] UTC time milliseconds: ${appointmentTimeUtc.millisecondsSinceEpoch}');
      // ignore: avoid_print
      print('[BookAppointment] Current UTC time: ${DateTime.now().toUtc().toIso8601String()}');
      // ignore: avoid_print
      print('[BookAppointment] Current UTC milliseconds: ${DateTime.now().toUtc().millisecondsSinceEpoch}');

      final created = await AppointmentService().create(
        patientId: widget.patientId,
        doctorId: _selected!.id,
        appointmentTime: appointmentTimeUtc,
        reason: reason,
        symptoms: _symptomsCtrl.text.trim().isEmpty ? null : _symptomsCtrl.text.trim(),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        amount: _staticAmount ? int.tryParse(_amountCtrl.text) : null,
      );

      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white),
              SizedBox(width: 8),
              Text('Đặt lịch thành công!'),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
      
      Navigator.pop(context, created);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tạo lịch thất bại: $e'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }
}

// ================== SUB-WIDGETS ==================

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF0EA5E9).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF0EA5E9), size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Color(0xFF0F172A),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DoctorPicker extends StatelessWidget {
  final List<DoctorBrief> doctors;
  final DoctorBrief? selected;
  final ValueChanged<DoctorBrief?> onChanged;
  final ValueChanged<DoctorBrief>? onViewProfile;
  
  const _DoctorPicker({
    required this.doctors,
    required this.selected,
    required this.onChanged,
    this.onViewProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          DropdownButtonFormField<DoctorBrief>(
            isExpanded: true,
            value: selected,
            menuMaxHeight: 360,
            decoration: InputDecoration(
              hintText: 'Chọn bác sĩ...',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFF0EA5E9), width: 2),
              ),
            ),
            items: [
              for (final d in doctors)
                DropdownMenuItem(
                  value: d,
                  child: DoctorDropdownItem(doctor: d),
                ),
            ],
            selectedItemBuilder: (context) => [
              for (final d in doctors)
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          safeInitials(d.name, max: 1).toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
            onChanged: onChanged,
          ),
          if (selected != null) ...[
            const SizedBox(height: 14),
            DoctorPreviewCard(
              doctor: selected!,
              onViewProfile: onViewProfile != null ? () => onViewProfile!(selected!) : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// Widget hiển thị một slot thời gian
/// 
/// Chức năng:
/// - Hiển thị slot available: có thể chọn, có gradient khi selected
/// - Hiển thị slot booked: disabled, có icon và màu khác để phân biệt
/// - Hiển thị slot past: disabled, màu xám
class _TimeChip extends StatelessWidget {
  final DateTime dt;
  final bool selected;
  final bool available;
  final bool booked;
  final bool past;
  final VoidCallback? onSelected;
  
  const _TimeChip({
    required this.dt,
    required this.selected,
    required this.available,
    required this.booked,
    required this.past,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final local = dt.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    
    final isDisabled = !available || past || booked;
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: isDisabled ? null : onSelected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            gradient: selected && available
                ? const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                  )
                : null,
            color: selected && available
                ? null
                : booked
                    ? Colors.orange.withOpacity(0.1)
                    : past
                        ? cs.surfaceContainerHighest
                        : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected && available
                  ? const Color(0xFF0EA5E9)
                  : booked
                      ? Colors.orange.withOpacity(0.5)
                      : past
                          ? cs.outlineVariant.withOpacity(0.3)
                          : const Color(0xFFE2E8F0),
              width: booked ? 1.5 : 1,
            ),
            boxShadow: selected && available
                ? [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                booked
                    ? Icons.event_busy_rounded
                    : past
                        ? Icons.access_time_filled_rounded
                        : Icons.access_time_rounded,
                size: 16,
                color: selected && available
                    ? Colors.white
                    : booked
                        ? Colors.orange.shade700
                        : past
                            ? cs.onSurfaceVariant.withOpacity(0.5)
                            : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Text(
                '$hh:$mm',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: selected && available
                      ? Colors.white
                      : booked
                          ? Colors.orange.shade800
                          : past
                              ? cs.onSurfaceVariant.withOpacity(0.5)
                              : const Color(0xFF0F172A),
                ),
              ),
              if (booked) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.lock_rounded,
                  size: 12,
                  color: Colors.orange.shade700,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final int maxLines;
  final bool isRequired;

  const _ModernTextField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.maxLines = 1,
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          labelText: isRequired ? '$label *' : label,
          hintText: hint,
          hintStyle: TextStyle(
            color: const Color(0xFF94A3B8).withOpacity(0.6),
          ),
          prefixIcon: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0EA5E9).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF0EA5E9), size: 20),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }
}

class _QrConfigCard extends StatelessWidget {
  final bool staticAmount;
  final ValueChanged<bool> onToggle;
  final TextEditingController amountCtrl;

  const _QrConfigCard({
    required this.staticAmount,
    required this.onToggle,
    required this.amountCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0EA5E9).withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              title: const Text(
                'QR cố định số tiền',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Tắt để dùng QR động (nhập tiền khi quét)',
                style: TextStyle(fontSize: 12),
              ),
              value: staticAmount,
              onChanged: onToggle,
              activeColor: const Color(0xFF10B981),
            ),
          ),
          if (staticAmount) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  labelText: 'Số tiền thanh toán',
                  prefixIcon: Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.payments_rounded,
                      color: Color(0xFF10B981),
                      size: 20,
                    ),
                  ),
                  suffixText: 'đ',
                  suffixStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF10B981),
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0EA5E9).withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF0EA5E9).withOpacity(0.2),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Color(0xFF0EA5E9),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gợi ý: Đặt bằng phí cơ bản để bệnh nhân thanh toán trước',
                      style: TextStyle(
                        color: const Color(0xFF0EA5E9).withOpacity(0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ConfirmRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  
  const _ConfirmRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: Color(0xFF0F172A),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipInfo extends StatelessWidget {
  final String text;
  final IconData icon;
  final Color color;
  
  const _ChipInfo({
    required this.text,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
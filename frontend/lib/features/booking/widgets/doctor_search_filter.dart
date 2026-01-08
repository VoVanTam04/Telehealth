import 'package:flutter/material.dart';
import '../../../utils/format.dart';
import '../../../services/doctor_service.dart';
import '../../../app_config.dart';
import '../../../utils/initials.dart';

class DoctorSearchAndFilter extends StatefulWidget {
  final TextEditingController searchCtrl;
  final String searchQuery;
  final String? filterSpecialty;
  final String? filterCity;
  final int? filterMinFee;
  final int? filterMaxFee;
  final List<String> availableSpecialties;
  final List<String> availableCities;
  final ValueChanged<String> onSearchChanged;
  final void Function(String?, String?, int?, int?) onFilterChanged;

  const DoctorSearchAndFilter({
    required this.searchCtrl,
    required this.searchQuery,
    required this.filterSpecialty,
    required this.filterCity,
    required this.filterMinFee,
    required this.filterMaxFee,
    required this.availableSpecialties,
    required this.availableCities,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  @override
  State<DoctorSearchAndFilter> createState() => _DoctorSearchAndFilterState();
}

class _DoctorSearchAndFilterState extends State<DoctorSearchAndFilter> {
  bool _showFilters = false;
  
  // Lưu filter tạm thời (chưa áp dụng)
  String? _tempSpecialty;
  String? _tempCity;
  final _minFeeCtrl = TextEditingController();
  final _maxFeeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Khởi tạo giá trị từ props
    _tempSpecialty = widget.filterSpecialty;
    _tempCity = widget.filterCity;
    _minFeeCtrl.text = widget.filterMinFee?.toString() ?? '';
    _maxFeeCtrl.text = widget.filterMaxFee?.toString() ?? '';
  }

  @override
  void didUpdateWidget(DoctorSearchAndFilter oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Cập nhật giá trị tạm thời khi props thay đổi từ bên ngoài
    if (oldWidget.filterSpecialty != widget.filterSpecialty) {
      _tempSpecialty = widget.filterSpecialty;
    }
    if (oldWidget.filterCity != widget.filterCity) {
      _tempCity = widget.filterCity;
    }
    if (oldWidget.filterMinFee != widget.filterMinFee) {
      _minFeeCtrl.text = widget.filterMinFee?.toString() ?? '';
    }
    if (oldWidget.filterMaxFee != widget.filterMaxFee) {
      _maxFeeCtrl.text = widget.filterMaxFee?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _minFeeCtrl.dispose();
    _maxFeeCtrl.dispose();
    super.dispose();
  }

  void _applyFilters() {
    final minFee = _minFeeCtrl.text.trim().isEmpty 
        ? null 
        : int.tryParse(_minFeeCtrl.text.trim());
    final maxFee = _maxFeeCtrl.text.trim().isEmpty 
        ? null 
        : int.tryParse(_maxFeeCtrl.text.trim());
    
    widget.onFilterChanged(_tempSpecialty, _tempCity, minFee, maxFee);
  }

  void _clearFilters() {
    setState(() {
      _tempSpecialty = null;
      _tempCity = null;
      _minFeeCtrl.clear();
      _maxFeeCtrl.clear();
    });
    widget.onFilterChanged(null, null, null, null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Search bar
        Container(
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
            controller: widget.searchCtrl,
            decoration: InputDecoration(
              hintText: 'Tìm kiếm bác sĩ...',
              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF0EA5E9)),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.searchQuery.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 20),
                      onPressed: () {
                        widget.searchCtrl.clear();
                        widget.onSearchChanged('');
                      },
                    ),
                  IconButton(
                    icon: Icon(
                      _showFilters ? Icons.filter_list_rounded : Icons.filter_list_outlined,
                      color: const Color(0xFF0EA5E9),
                    ),
                    onPressed: () => setState(() => _showFilters = !_showFilters),
                  ),
                ],
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (value) {
              // Debounce search - chỉ search khi user ngừng gõ 500ms
              Future.delayed(const Duration(milliseconds: 500), () {
                if (widget.searchCtrl.text == value) {
                  widget.onSearchChanged(value);
                }
              });
            },
          ),
        ),
        // Filter panel
        if (_showFilters) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.tune_rounded, color: Color(0xFF0EA5E9), size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Bộ lọc',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: _clearFilters,
                      child: const Text('Xóa bộ lọc', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Specialty filter
                if (widget.availableSpecialties.isNotEmpty) ...[
                  const Text(
                    'Chuyên khoa',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final spec in widget.availableSpecialties)
                        FilterChip(
                          label: Text(spec),
                          selected: _tempSpecialty == spec,
                          onSelected: (selected) {
                            setState(() {
                              _tempSpecialty = selected ? spec : null;
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                // City filter
                if (widget.availableCities.isNotEmpty) ...[
                  const Text(
                    'Thành phố',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final city in widget.availableCities)
                        FilterChip(
                          label: Text(city),
                          selected: _tempCity == city,
                          onSelected: (selected) {
                            setState(() {
                              _tempCity = selected ? city : null;
                            });
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                // Fee range
                const Text(
                  'Khoảng phí',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _minFeeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: 'Từ (đ)',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _maxFeeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: 'Đến (đ)',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                // Nút Áp dụng
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _applyFilters,
                    icon: const Icon(Icons.filter_alt_rounded, size: 20),
                    label: const Text(
                      'Áp dụng bộ lọc',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      backgroundColor: const Color(0xFF0EA5E9),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../services/medical_record_service.dart';
import '../../../services/medical_record_file_service.dart';

class MedicalRecordDetailScreen extends StatefulWidget {
  final int recordId;
  
  const MedicalRecordDetailScreen({
    super.key,
    required this.recordId,
  });

  @override
  State<MedicalRecordDetailScreen> createState() => _MedicalRecordDetailScreenState();
}

class _MedicalRecordDetailScreenState extends State<MedicalRecordDetailScreen> 
    with SingleTickerProviderStateMixin {
  final _service = MedicalRecordService();
  MedicalRecord? _record;
  bool _loading = true;
  bool _uploading = false;
  
  late AnimationController _animController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    ));
    
    print('[MedicalRecordDetailScreen] initState called with recordId: ${widget.recordId}');
    _loadRecord();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadRecord() async {
    print('[MedicalRecordDetailScreen] _loadRecord called for recordId: ${widget.recordId}');
    setState(() => _loading = true);
    try {
      print('[MedicalRecordDetailScreen] Calling service.getRecord(${widget.recordId})');
      final record = await _service.getRecord(widget.recordId);
      print('[MedicalRecordDetailScreen] Received record with ID: ${record.id}');
      if (!mounted) {
        print('[MedicalRecordDetailScreen] Widget not mounted, returning');
        return;
      }
      setState(() {
        _record = record;
        _loading = false;
      });
      _animController.forward();
      print('[MedicalRecordDetailScreen] Record loaded successfully');
    } catch (e) {
      print('[MedicalRecordDetailScreen] Error loading medical record ${widget.recordId}: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error_outline, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(child: Text('Lỗi tải hồ sơ: ${e.toString()}')),
            ],
          ),
          backgroundColor: Colors.red.shade600,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          duration: const Duration(seconds: 4),
        ),
      );
      setState(() {
        _record = null;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateFormat = DateFormat('dd/MM/yyyy');
    final timeFormat = DateFormat('HH:mm');

    return Scaffold(
      backgroundColor: cs.surface,
      floatingActionButton: _record == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _uploading ? null : _pickAndUploadFile,
              icon: _uploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.attach_file_rounded),
              label: Text(_uploading ? 'Đang tải...' : 'Đính kèm tài liệu'),
            ),
      body: CustomScrollView(
        slivers: [
          // Modern app bar with glass effect
          SliverAppBar(
            expandedHeight: 160,
            floating: false,
            pinned: true,
            stretch: true,
            elevation: 0,
            backgroundColor: cs.surface,
            surfaceTintColor: cs.surfaceTint,
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Material(
                color: cs.surfaceContainerHighest.withOpacity(0.8),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.only(left: 16, bottom: 16, right: 16),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chi tiết hồ sơ',
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                    ),
                  ),
                  if (!_loading && _record != null)
                    Text(
                      dateFormat.format(_record!.visitDate),
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      cs.primaryContainer.withOpacity(0.1),
                      cs.surface,
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Content
          SliverToBoxAdapter(
            child: _loading
                ? Padding(
                    padding: const EdgeInsets.all(64),
                    child: Center(
                      child: Column(
                        children: [
                          SizedBox(
                            width: 50,
                            height: 50,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'Đang tải hồ sơ...',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _record == null
                    ? _buildEmptyState(cs, 'Không tìm thấy hồ sơ', 'Vui lòng thử lại sau')
                    : _buildContent(cs, dateFormat, timeFormat),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme cs, String title, String subtitle) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: cs.errorContainer.withOpacity(0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.medical_information_outlined,
                size: 60,
                color: cs.error,
              ),
            ),
            const SizedBox(height: 32),
            Text(
              title,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              subtitle,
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

  Widget _buildContent(ColorScheme cs, DateFormat dateFormat, DateFormat timeFormat) {
    final hasData = 
        (_record!.chiefComplaint != null && _record!.chiefComplaint!.isNotEmpty) ||
        (_record!.symptoms != null && _record!.symptoms!.isNotEmpty) ||
        (_record!.diagnosis != null && _record!.diagnosis!.isNotEmpty) ||
        (_record!.treatment != null && _record!.treatment!.isNotEmpty) ||
        (_record!.prescription != null && _record!.prescription!.isNotEmpty) ||
        (_record!.notes != null && _record!.notes!.isNotEmpty) ||
        (_record!.attachments != null && _record!.attachments!.isNotEmpty);

    if (!hasData) {
      return _buildEmptyState(
        cs, 
        'Hồ sơ chưa có thông tin', 
        'Hồ sơ này chưa được điền thông tin chi tiết'
      );
    }

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header card with visit info
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      cs.primaryContainer,
                      cs.primaryContainer.withOpacity(0.7),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: cs.primary.withOpacity(0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: cs.primary.withOpacity(0.2),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            size: 24,
                            color: cs.primary,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ngày khám bệnh',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onPrimaryContainer.withOpacity(0.7),
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                dateFormat.format(_record!.visitDate),
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onPrimaryContainer,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cs.primary.withOpacity(0.2),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 16,
                                color: cs.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                timeFormat.format(_record!.visitDate),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (_record!.doctorName != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cs.surface.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: cs.outline.withOpacity(0.1),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: cs.tertiaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.person_rounded,
                                size: 20,
                                color: cs.onTertiaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Bác sĩ điều trị',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'BS. ${_record!.doctorName}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: cs.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Section title
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 12),
                child: Text(
                  'Thông tin khám bệnh',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                    letterSpacing: -0.3,
                  ),
                ),
              ),

              // Medical sections
              if (_record!.chiefComplaint != null && _record!.chiefComplaint!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Lý do khám',
                  icon: Icons.info_outline_rounded,
                  content: _record!.chiefComplaint!,
                  cs: cs,
                  accentColor: cs.tertiary,
                ),

              if (_record!.symptoms != null && _record!.symptoms!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Triệu chứng',
                  icon: Icons.sick_rounded,
                  content: _record!.symptoms!,
                  cs: cs,
                  accentColor: Colors.orange,
                ),

              if (_record!.diagnosis != null && _record!.diagnosis!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Chẩn đoán',
                  icon: Icons.medical_services_rounded,
                  content: _record!.diagnosis!,
                  cs: cs,
                  isImportant: true,
                  accentColor: cs.error,
                ),

              if (_record!.treatment != null && _record!.treatment!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Phương pháp điều trị',
                  icon: Icons.healing_rounded,
                  content: _record!.treatment!,
                  cs: cs,
                  accentColor: Colors.green,
                ),

              if (_record!.prescription != null &&
                  _record!.prescription!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Đơn thuốc',
                  icon: Icons.medication_rounded,
                  content: _formatPrescriptionPretty(_record!.prescription!),
                  cs: cs,
                  accentColor: Colors.purple,
                ),

              if (_record!.notes != null && _record!.notes!.isNotEmpty)
                _ModernSectionCard(
                  title: 'Ghi chú',
                  icon: Icons.notes_rounded,
                  content: _record!.notes!,
                  cs: cs,
                  accentColor: cs.secondary,
                ),

              if (_record!.attachments != null &&
                  _record!.attachments!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding:
                            const EdgeInsets.only(left: 4, top: 16, bottom: 8),
                        child: Text(
                          'Tài liệu đính kèm',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      ..._buildAttachmentList(cs),
                    ],
                  ),
                ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  /// Chuyển chuỗi JSON đơn thuốc thành dạng dễ đọc.
  /// Nếu parse lỗi hoặc không đúng cấu trúc, trả về nguyên văn.
  String _formatPrescriptionPretty(String raw) {
    try {
      final decoded = jsonDecode(raw);
      final List<dynamic> list;

      if (decoded is List) {
        list = decoded;
      } else if (decoded is Map<String, dynamic>) {
        list = [decoded];
      } else {
        return raw;
      }

      if (list.isEmpty) return raw;

      final buffer = StringBuffer();

      for (var i = 0; i < list.length; i++) {
        final item = (list[i] as Map).cast<String, dynamic>();
        final name = (item['name'] ?? '').toString();
        final dosage = (item['dosage'] ?? '').toString();
        final frequency = (item['frequency'] ?? '').toString();
        final duration = (item['duration'] ?? '').toString();
        final note = (item['note'] ?? '').toString();

        if (i > 0) buffer.writeln('');
        buffer.writeln('${i + 1}. ${name.isEmpty ? 'Thuốc' : name}');
        if (dosage.isNotEmpty) {
          buffer.writeln('   • Liều dùng: $dosage');
        }
        if (frequency.isNotEmpty) {
          buffer.writeln('   • Số lần: $frequency');
        }
        if (duration.isNotEmpty) {
          buffer.writeln('   • Thời gian: $duration');
        }
        if (note.isNotEmpty) {
          buffer.writeln('   • Ghi chú: $note');
        }
      }

      return buffer.toString();
    } catch (_) {
      return raw;
    }
  }

  List<Widget> _buildAttachmentList(ColorScheme cs) {
    final attachments = _record!.attachments ?? [];

    IconData _iconForMime(String? mime) {
      if (mime == null) return Icons.insert_drive_file_rounded;
      if (mime.startsWith('image/')) return Icons.image_rounded;
      if (mime == 'application/pdf') return Icons.picture_as_pdf_rounded;
      if (mime.contains('word') || mime.contains('officedocument')) {
        return Icons.description_rounded;
      }
      return Icons.insert_drive_file_rounded;
    }

    return attachments.map<Widget>((a) {
      final map = (a as Map).cast<String, dynamic>();
      final name = map['originalName'] as String? ?? 'Tài liệu';
      final url = map['url'] as String?;
      final mime = map['mimeType'] as String?;
      final uploadedAt = map['uploadedAt'] as String?;

      DateTime? uploaded;
      if (uploadedAt != null) {
        try {
          uploaded = DateTime.parse(uploadedAt).toLocal();
        } catch (_) {}
      }

      return Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: cs.outlineVariant.withOpacity(0.4),
            width: 1,
          ),
        ),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: cs.primaryContainer,
            child: Icon(
              _iconForMime(mime),
              color: cs.onPrimaryContainer,
            ),
          ),
          title: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          subtitle: uploaded == null
              ? null
              : Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(uploaded),
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                ),
          trailing: Icon(
            Icons.open_in_new_rounded,
            color: cs.primary,
          ),
          onTap: url == null ? null : () => _openUrl(url),
        ),
      );
    }).toList();
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được tài liệu')),
      );
    }
  }

  Future<void> _pickAndUploadFile() async {
    final cs = Theme.of(context).colorScheme;
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;

      final path = result.files.single.path;
      if (path == null) return;

      setState(() => _uploading = true);
      final file = File(path);

      await MedicalRecordFileService.uploadFile(
        recordId: widget.recordId,
        file: file,
      );

      await _loadRecord();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Đã đính kèm tài liệu vào hồ sơ'),
          backgroundColor: cs.primary,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi upload tài liệu: $e'),
          backgroundColor: cs.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }
}

class _ModernSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String content;
  final bool isImportant;
  final ColorScheme cs;
  final Color accentColor;

  const _ModernSectionCard({
    required this.title,
    required this.icon,
    required this.content,
    required this.cs,
    required this.accentColor,
    this.isImportant = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isImportant 
              ? accentColor.withOpacity(0.3)
              : cs.outlineVariant.withOpacity(0.5),
          width: isImportant ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isImportant
                ? accentColor.withOpacity(0.12)
                : cs.shadow.withOpacity(0.06),
            blurRadius: isImportant ? 12 : 6,
            offset: Offset(0, isImportant ? 4 : 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surfaceContainerLowest,
                isImportant 
                    ? accentColor.withOpacity(0.03)
                    : cs.surfaceContainerLowest,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            accentColor.withOpacity(0.15),
                            accentColor.withOpacity(0.08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: accentColor.withOpacity(0.2),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        icon,
                        size: 20,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    if (isImportant)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              accentColor.withOpacity(0.15),
                              accentColor.withOpacity(0.08),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: accentColor.withOpacity(0.3),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.priority_high_rounded,
                              size: 12,
                              color: accentColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Quan trọng',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accentColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHigh.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: cs.outlineVariant.withOpacity(0.3),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    content,
                    style: TextStyle(
                      fontSize: 14,
                      color: cs.onSurface,
                      height: 1.6,
                      letterSpacing: 0.1,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
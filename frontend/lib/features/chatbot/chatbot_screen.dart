import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../../services/chatbot_service.dart';
import '../../services/session_service.dart';
import '../../services/doctor_service.dart';
import '../booking/book_appointment_screen.dart';
import '../../app_config.dart';
import '../../widgets/safe_avatar.dart';

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key});

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _chatbotService = ChatbotService();
  
  List<ChatMessage> _messages = [];
  String? _sessionId;
  bool _isLoading = false;
  bool _isInitializing = true;
  static const String _lastSessionIdKey = 'chatbot_last_session_id';

  @override
  void initState() {
    super.initState();
    _initializeConversation();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initializeConversation() async {
    try {
      // Kiểm tra xem có sessionId cũ không
      final prefs = await SharedPreferences.getInstance();
      final lastSessionId = prefs.getString(_lastSessionIdKey);
      
      if (lastSessionId != null && lastSessionId.isNotEmpty) {
        // Có session cũ → Load lại lịch sử
        try {
          final history = await _chatbotService.getHistory(sessionId: lastSessionId);
          if (history.isNotEmpty) {
            setState(() {
              _sessionId = lastSessionId;
              _messages = history;
              _isInitializing = false;
            });
            _scrollToBottom();
            return;
          }
        } catch (e) {
          // Nếu load history fail, tạo session mới
          print('Failed to load history: $e');
        }
      }
      
      // Không có session cũ hoặc load fail → Tạo session mới
      final response = await _chatbotService.startConversation();
      setState(() {
        _sessionId = response.sessionId;
        _messages.add(ChatMessage(
          role: 'assistant',
          message: response.message,
          createdAt: DateTime.now(),
        ));
        _isInitializing = false;
      });
      
      // Lưu sessionId mới
      await prefs.setString(_lastSessionIdKey, response.sessionId);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isInitializing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: ${e.toString()}')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _isLoading) return;

    // Thêm user message vào UI ngay
    final userMessage = ChatMessage(
      role: 'user',
      message: text,
      createdAt: DateTime.now(),
    );
    setState(() {
      _messages.add(userMessage);
      _isLoading = true;
    });
    _controller.clear();
    _scrollToBottom();

    try {
      final response = await _chatbotService.sendMessage(
        message: text,
        sessionId: _sessionId,
      );

      // Thêm assistant response
      setState(() {
        _messages.add(ChatMessage(
          role: 'assistant',
          message: response.message,
          createdAt: DateTime.now(),
          metadata: response.metadata != null
              ? {
                  'collectedSymptoms': response.metadata!.collectedSymptoms,
                  'riskAssessment': response.metadata!.riskAssessment != null
                      ? {
                          'riskLevel': response.metadata!.riskAssessment!.riskLevel,
                          'riskScore': response.metadata!.riskAssessment!.riskScore,
                          'suggestion': response.metadata!.riskAssessment!.suggestion,
                          'specialty': response.metadata!.riskAssessment!.specialty,
                          'urgency': response.metadata!.riskAssessment!.urgency,
                        }
                      : null,
                }
              : null,
        ));
        _sessionId = response.sessionId;
        _isLoading = false;
      });
      
      // Lưu sessionId mới nhất
      if (response.sessionId.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastSessionIdKey, response.sessionId);
      }
      
      _scrollToBottom();

      // ❌ BỎ: Không tự động hiện dialog đánh giá nguy cơ
      // User sẽ thấy button "Đặt lịch khám" trong chat bubble và tự click khi muốn
      // if (response.shouldEvaluate && response.metadata?.riskAssessment != null) {
      //   _showRiskAssessmentDialog(response.metadata!.riskAssessment!);
      // }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: ${e.toString()}')),
      );
    }
  }

  void _showRiskAssessmentDialog(RiskAssessment risk) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đánh giá nguy cơ'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mức độ nguy cơ: ${risk.riskLevel.toUpperCase()}'),
            const SizedBox(height: 8),
            Text('Khuyến nghị: ${risk.suggestion}'),
            if (risk.specialty != null) ...[
              const SizedBox(height: 8),
              Text('Chuyên khoa gợi ý: ${risk.specialty}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
          // ✅ Thêm button "Đặt lịch khám" nếu nguy cơ trung bình hoặc cao
          if (risk.riskLevel == 'trung bình' || risk.riskLevel == 'cao')
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _createAppointmentFromChatbot(risk);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF667eea),
                foregroundColor: Colors.white,
              ),
              child: const Text('Đặt lịch khám'),
            ),
        ],
      ),
    );
  }

  Future<void> _createAppointmentFromChatbot(RiskAssessment risk) async {
    if (_sessionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không tìm thấy session ID')),
      );
      return;
    }

    try {
      setState(() => _isLoading = true);

      // Lấy danh sách doctors gợi ý từ AI
      final doctorsResult = await _chatbotService.suggestDoctors(
        specialty: risk.specialty,
        sessionId: _sessionId,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      final List<dynamic> doctorsData = doctorsResult['doctors'] ?? [];
      if (doctorsData.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tìm thấy bác sĩ phù hợp')),
        );
        return;
      }

      // Dialog chọn doctor
      final selectedDoctor = await _showDoctorSelectionDialog(
        doctorsData,
        risk.specialty ?? 'Chuyên khoa phù hợp',
      );

      if (selectedDoctor == null) return; // User cancel

      // Navigate đến booking screen với bác sĩ đã chọn (bệnh nhân tự điền các thông tin khác)
      if (!mounted) return;
      
      // Lấy patientId từ session
      final userProfile = SessionService.I.user;
      if (userProfile == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tìm thấy thông tin người dùng')),
        );
        return;
      }

      final patientIdInt = int.tryParse(userProfile.id);
      if (patientIdInt == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lỗi: Không thể xác định ID người dùng')),
        );
        return;
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => BookAppointmentScreenNew(
            patientId: patientIdInt,
            preselectedDoctor: selectedDoctor,
            // Không truyền preselectedTime, preselectedReason, preselectedSymptoms, preselectedNote
            // Để bệnh nhân tự điền trong booking screen
          ),
        ),
      );

      // Hiển thị thông báo
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng hoàn tất thông tin đặt lịch'),
          backgroundColor: Colors.blue,
          duration: Duration(seconds: 3),
        ),
      );

    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Dialog chọn doctor với AI gợi ý
  Future<DoctorBrief?> _showDoctorSelectionDialog(
    List<dynamic> doctorsData,
    String specialty,
  ) async {
    final doctors = doctorsData.map((d) => DoctorBrief.fromJson(d)).toList();

    return showDialog<DoctorBrief>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.medical_services, color: Color(0xFF667eea)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Chọn bác sĩ'),
                  Text(
                    specialty,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: doctors.length,
            itemBuilder: (context, index) {
              final doctor = doctors[index];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: SafeAvatar(
                    avatarUrl: doctor.avatar,
                    name: doctor.name,
                    radius: 24,
                  ),
                  title: Text(
                    doctor.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (doctor.specialty != null)
                        Text('Chuyên khoa: ${doctor.specialty}'),
                      if (doctor.city != null) Text('Thành phố: ${doctor.city}'),
                      if (doctor.fee != null)
                        Text('Phí khám: ${NumberFormat('#,###').format(doctor.fee)} VNĐ'),
                      if (doctor.averageRating != null)
                        Row(
                          children: [
                            const Icon(Icons.star, color: Colors.amber, size: 16),
                            const SizedBox(width: 4),
                            Text('${doctor.averageRating!.toStringAsFixed(1)}'),
                            if (doctor.totalReviews != null)
                              Text(' (${doctor.totalReviews} đánh giá)'),
                          ],
                        ),
                    ],
                  ),
                  onTap: () => Navigator.pop(context, doctor),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
  }

  /// Dialog chọn thời gian với validation
  Future<DateTime?> _showTimeSelectionDialog(DoctorBrief doctor) async {
    DateTime? selectedDate;
    String? selectedTime;

    return showDialog<DateTime>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.calendar_today, color: Color(0xFF667eea)),
              SizedBox(width: 8),
              Text('Chọn thời gian'),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Date picker
                ListTile(
                  leading: const Icon(Icons.date_range),
                  title: const Text('Ngày khám'),
                  subtitle: Text(
                    selectedDate != null
                        ? DateFormat('dd/MM/yyyy').format(selectedDate!)
                        : 'Chọn ngày',
                  ),
                  onTap: () async {
                    // ✅ Mặc định chọn ngày mai (không phải hôm nay để tránh slots quá khứ)
                    final tomorrow = DateTime.now().add(const Duration(days: 1));
                    final date = await showDatePicker(
                      context: context,
                      initialDate: selectedDate ?? tomorrow,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 90)),
                    );
                    if (date != null) {
                      setDialogState(() {
                        selectedDate = date;
                        selectedTime = null; // Reset time khi đổi ngày
                      });
                    }
                  },
                ),
                const Divider(),
                // Time slots
                if (selectedDate != null) ...[
                  FutureBuilder<Map<String, dynamic>>(
                    future: _chatbotService.checkDoctorAvailability(
                      doctorId: doctor.id,
                      date: DateFormat('yyyy-MM-dd').format(selectedDate!),
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(),
                        );
                      }

                      if (snapshot.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Text('Lỗi: ${snapshot.error}'),
                        );
                      }

                      final data = snapshot.data ?? {};
                      final slots = data['slots'] as List<dynamic>? ?? [];

                      if (slots.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Text('Không có slot khả dụng trong ngày này'),
                        );
                      }

                      return SizedBox(
                        height: 200,
                        child: GridView.builder(
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            childAspectRatio: 2.5,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: slots.length,
                          itemBuilder: (context, index) {
                            final slot = slots[index];
                            final time = DateTime.parse(slot['time'] as String);
                            final isSelected = selectedTime == slot['time'];

                            return InkWell(
                              onTap: () {
                                setDialogState(() {
                                  selectedTime = slot['time'] as String;
                                });
                              },
                              child: Container(
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF667eea)
                                      : Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFF667eea)
                                        : Colors.grey.shade300,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    DateFormat('HH:mm').format(time),
                                    style: TextStyle(
                                      color: isSelected ? Colors.white : Colors.black,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text('Vui lòng chọn ngày trước'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: (selectedDate != null && selectedTime != null)
                  ? () {
                      final dateTime = DateTime.parse(selectedTime!);
                      Navigator.pop(context, dateTime);
                    }
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF667eea),
                foregroundColor: Colors.white,
              ),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );
  }

  /// Dialog preview appointment trước khi confirm
  Future<bool> _showAppointmentPreviewDialog(
    DoctorBrief doctor,
    DateTime appointmentTime,
    RiskAssessment risk,
  ) async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.preview, color: Color(0xFF667eea)),
            SizedBox(width: 8),
            Text('Xem trước lịch hẹn'),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Doctor info
              Card(
                child: ListTile(
                  leading: SafeAvatar(
                    avatarUrl: doctor.avatar,
                    name: doctor.name,
                    radius: 24,
                  ),
                  title: Text(doctor.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (doctor.specialty != null)
                        Text('Chuyên khoa: ${doctor.specialty}'),
                      if (doctor.fee != null)
                        Text('Phí khám: ${NumberFormat('#,###').format(doctor.fee)} VNĐ'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Appointment time
              _buildPreviewItem(
                Icons.calendar_today,
                'Thời gian',
                DateFormat('dd/MM/yyyy HH:mm').format(appointmentTime),
              ),
              const SizedBox(height: 8),
              // Risk assessment
              _buildPreviewItem(
                Icons.assessment,
                'Đánh giá nguy cơ',
                risk.riskLevel.toUpperCase(),
              ),
              const SizedBox(height: 8),
              // Suggestion
              _buildPreviewItem(
                Icons.lightbulb,
                'Khuyến nghị',
                risk.suggestion,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF667eea),
              foregroundColor: Colors.white,
            ),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ).then((value) => value ?? false);
  }

  Widget _buildPreviewItem(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Colors.grey),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Tạo conversation mới (xóa session cũ)
  Future<void> _startNewConversation() async {
    // Xóa sessionId cũ
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastSessionIdKey);
    
    // Reset state
    setState(() {
      _messages = [];
      _sessionId = null;
      _isInitializing = true;
    });
    
    // Tạo conversation mới
    await _initializeConversation();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.smart_toy, color: Colors.white),
            SizedBox(width: 8),
            Text('Trợ lý Y tế AI'),
          ],
        ),
        backgroundColor: const Color(0xFF667eea),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // Nút để tạo conversation mới
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Cuộc trò chuyện mới',
            onPressed: _isLoading ? null : () => _startNewConversation(),
          ),
        ],
      ),
      body: _isInitializing
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Messages list
                Expanded(
                  child: _messages.isEmpty
                      ? const Center(
                          child: Text('Bắt đầu trò chuyện với trợ lý AI...'),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            return _ChatBubble(
                              message: msg.message,
                              isUser: msg.role == 'user',
                              metadata: msg.metadata,
                              isLoading: _isLoading,
                              onBookAppointment: _createAppointmentFromChatbot,
                            );
                          },
                        ),
                ),

                // Input area
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 10,
                        offset: const Offset(0, -2),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              decoration: InputDecoration(
                                hintText: 'Nhập tin nhắn...',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide.none,
                                ),
                                filled: true,
                                fillColor: Colors.grey.shade100,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                              ),
                              maxLines: null,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendMessage(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF667eea), Color(0xFF764ba2)],
                              ),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: IconButton(
                              onPressed: _isLoading ? null : _sendMessage,
                              icon: _isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                      ),
                                    )
                                  : const Icon(Icons.send, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final String message;
  final bool isUser;
  final Map<String, dynamic>? metadata;
  final bool isLoading;
  final Function(RiskAssessment)? onBookAppointment;

  const _ChatBubble({
    required this.message,
    required this.isUser,
    this.metadata,
    this.isLoading = false,
    this.onBookAppointment,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser
              ? const Color(0xFF667eea)
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20).copyWith(
            bottomLeft: isUser ? const Radius.circular(20) : const Radius.circular(4),
            bottomRight: isUser ? const Radius.circular(4) : const Radius.circular(20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: TextStyle(
                color: isUser ? Colors.white : Colors.black87,
                fontSize: 15,
              ),
            ),
            // Hiển thị risk assessment nếu có
            if (metadata != null && metadata!['riskAssessment'] != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isUser
                      ? Colors.white.withOpacity(0.2)
                      : const Color(0xFF667eea).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Đánh giá nguy cơ: ${metadata!['riskAssessment']['riskLevel'].toString().toUpperCase()}',
                      style: TextStyle(
                        color: isUser ? Colors.white : const Color(0xFF667eea),
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      metadata!['riskAssessment']['suggestion'] as String,
                      style: TextStyle(
                        color: isUser ? Colors.white70 : Colors.black87,
                        fontSize: 13,
                      ),
                    ),
                    if (metadata!['riskAssessment']['specialty'] != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Chuyên khoa: ${metadata!['riskAssessment']['specialty']}',
                        style: TextStyle(
                          color: isUser ? Colors.white70 : Colors.black87,
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    // ✅ Thêm button "Đặt lịch khám" nếu nguy cơ trung bình hoặc cao
                    if (!isUser && 
                        (metadata!['riskAssessment']['riskLevel'] == 'trung bình' || 
                         metadata!['riskAssessment']['riskLevel'] == 'cao')) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: isLoading || onBookAppointment == null ? null : () {
                            final riskData = metadata!['riskAssessment'];
                            onBookAppointment!(RiskAssessment(
                              riskLevel: riskData['riskLevel'] as String,
                              riskScore: (riskData['riskScore'] as num).toDouble(),
                              suggestion: riskData['suggestion'] as String,
                              specialty: riskData['specialty'] as String?,
                              urgency: riskData['urgency'] as String?,
                            ));
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF667eea),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.calendar_today, size: 18),
                                    SizedBox(width: 8),
                                    Text('Đặt lịch khám'),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


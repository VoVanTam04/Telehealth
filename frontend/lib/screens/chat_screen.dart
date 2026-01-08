import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../app_config.dart';
import '../services/session_service.dart';
import '../services/api_client.dart';
import '../services/appointment_service.dart';

/// Màn hình chat theo "phòng" (roomId) dùng Firebase Realtime Database.
/// Cấu trúc dữ liệu:
/// chats/{roomId}/messages/{autoId} -> {
///   senderId, senderName, text, timestamp
/// }
class ChatScreen extends StatefulWidget {
  final String roomId;     // định danh phòng chat (thường dùng id lịch hẹn)
  final String senderId;   // id người gửi hiện tại (BS/BN)
  final String senderName; // tên hiển thị người gửi hiện tại
  final int? toUserId;     // người nhận (để bắn FCM). Nếu null sẽ cố gắng suy ra.

  const ChatScreen({
    super.key,
    required this.roomId,
    required this.senderId,
    required this.senderName,
    this.toUserId,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  // Bộ đệm tin nhắn hiển thị trên UI (đơn giản: List<Map>)
  final List<Map> _messages = [];

  // Controller cho ô nhập
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  // Con trỏ tới node DB của phòng chat hiện tại
  late DatabaseReference chatRef;
  int? _fallbackToUserId;

  // Giữ subscription để hủy khi dispose (tránh memory leak)
  StreamSubscription? _chatSubscription;
  
  bool _isUploading = false;
  
  // Avatar của người nhận (recipient)
  String? _recipientAvatar;
  // Cache avatar của các sender
  final Map<String, String?> _senderAvatars = {};

  @override
  void initState() {
    super.initState();

    // Ưu tiên map về phòng theo ID lịch hẹn: chats/appointments/<id>/messages
    final apptId = _parseApptId(widget.roomId);
    if (apptId != null) {
      chatRef = FirebaseDatabase.instance.ref().child('chats').child('appointments').child('$apptId').child('messages');
      // Fallback: nếu chưa có toUserId, lấy nhanh từ chi tiết phiếu
      if ((widget.toUserId == null || widget.toUserId == 0)) {
        AppointmentService().getDetail(apptId).then((detail) {
          if (!mounted) return;
          setState(() {
            _fallbackToUserId = detail.patient?.id;
          });
          // Load avatar của recipient
          _loadRecipientAvatar();
        }).catchError((_) {});
      } else {
        // Load avatar của recipient nếu đã có toUserId
        _loadRecipientAvatar();
      }
    } else {
      // Fallback: dùng roomId thuần
      chatRef = FirebaseDatabase.instance.ref().child('chats').child(widget.roomId).child('messages');
    }

    // Lắng nghe sự kiện onChildAdded:
    // - Mỗi khi có 1 message con (autoId) được thêm vào /messages, callback được gọi.
    // - Khi đăng ký lần đầu, Firebase cũng "replay" các con hiện có theo thứ tự push key → bạn sẽ nhận được lịch sử.
    _chatSubscription = chatRef.onChildAdded.listen((event) {
      // Bảo vệ kiểu dữ liệu: snapshot.value là dynamic → ép về Map<String, dynamic>
      final msg = Map<String, dynamic>.from(event.snapshot.value as Map);

      if (!mounted) return;

      setState(() {
        // Thêm vào danh sách hiển thị
        // (Mặc định thứ tự đã đúng theo thời điểm push; nếu muốn chặt chẽ theo timestamp,
        //  có thể sort(_messages, key=timestamp) sau khi thêm)
        _messages.add(msg);
        // Sort theo timestamp để đảm bảo thứ tự đúng
        _messages.sort((a, b) {
          final tsA = a['timestamp'] ?? 0;
          final tsB = b['timestamp'] ?? 0;
          return tsA.compareTo(tsB);
        });
      });
      
      // Load avatar của sender nếu chưa có
      final senderId = msg['senderId']?.toString() ?? '';
      if (senderId.isNotEmpty && !_senderAvatars.containsKey(senderId)) {
        _loadSenderAvatar(senderId);
      }
      
      // Auto scroll to bottom
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    });
  }

  /// Gửi 1 tin nhắn:
  /// - Tạo object {senderId, senderName, text, timestamp}
  /// - push() để tạo autoId (đảm bảo thứ tự thời gian ổn định theo server time khoảng)
  /// - set(msg) ghi dữ liệu vào Realtime Database
  Future<void> sendMessage(String text) async {
    final msg = {
      'senderId': widget.senderId,
      'senderName': widget.senderName,
      'text': text,
      'timestamp': DateTime.now().millisecondsSinceEpoch, // dùng để sort nếu cần
    };

    // push() tạo key duy nhất, giúp lắng nghe theo onChildAdded có thứ tự ổn định
    await chatRef.push().set(msg);

    // Xóa input sau khi gửi
    _controller.clear();

    // 🔔 gọi FCM
    await _notifyRecipient(text);
  }

  int? _parseApptId(String roomId) {
    final m1 = RegExp(r'^appointment:(\d+)$').firstMatch(roomId);
    if (m1 != null) return int.tryParse(m1.group(1) ?? '');
    if (RegExp(r'^\d+$').hasMatch(roomId)) return int.tryParse(roomId);
    return null;
  }

  Future<void> _notifyRecipient(String text) async {
    try {
      // Ưu tiên toUserId truyền vào
      int toUserId = widget.toUserId ?? (_fallbackToUserId ?? 0);
      if (toUserId == 0) {
        // Nếu roomId dạng doctor_X_patient_Y, suy ra đối tượng nhận
        final m = RegExp(r'doctor_(\d+)_patient_(\d+)').firstMatch(widget.roomId);
        if (m != null) {
          final doctorId = int.tryParse(m.group(1) ?? '') ?? 0;
          final patientId = int.tryParse(m.group(2) ?? '') ?? 0;
          final meId = int.tryParse(SessionService.I.user?.id.toString() ?? '') ?? 0;
          toUserId = (meId == doctorId) ? patientId : doctorId;
        }
      }
      // Nếu vẫn chưa xác định, hoặc lỡ đặt nhầm chính mình → tra cứu từ danh sách của bệnh nhân
      final meId = int.tryParse(SessionService.I.user?.id.toString() ?? '') ?? 0;
      if (toUserId == 0 || toUserId == meId) {
        final apptId = _parseApptId(widget.roomId);
        if (apptId != null && meId != 0) {
          try {
            final list = await AppointmentService().listMine(role: 'patient', userId: meId);
            final found = list.firstWhere(
              (a) => int.tryParse(a.id.toString()) == apptId,
              orElse: () => list.isNotEmpty ? list.first : null as dynamic,
            );
            if (found != null) {
              final docId = int.tryParse(found.doctor.id.toString());
              if (docId != null && docId != 0 && docId != meId) {
                toUserId = docId;
              }
            }
          } catch (_) {}
        }
      }
      if (toUserId == 0) return;
      final jwt = SessionService.I.jwt;
      await ApiClient(jwt: jwt).post('/notifications/chat', body: {
        'toUserId': toUserId,
        'roomId': ( _parseApptId(widget.roomId) != null ) ? 'appointment:${_parseApptId(widget.roomId)}' : widget.roomId,
        'senderId': widget.senderId,
        'senderName': widget.senderName,
        'text': text,
      });
    } catch (_) {}
  }

  // Dialog chọn nguồn ảnh (Camera/Gallery)
  Future<ImageSource?> _showImageSourceDialog() async {
    return showDialog<ImageSource>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Chọn ảnh từ',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: Color(0xFF0EA5E9)),
              title: const Text('Máy ảnh'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: Color(0xFF0EA5E9)),
              title: const Text('Thư viện'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  // Preview và xác nhận trước khi upload ảnh
  Future<bool> _showImagePreviewDialog(String imagePath, String fileName, int fileSize) async {
    final sizeMB = (fileSize / (1024 * 1024)).toStringAsFixed(2);
    return await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Xem trước ảnh',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(imagePath),
                  width: 300,
                  height: 300,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                fileName,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                'Kích thước: $sizeMB MB',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Hủy'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Gửi'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ) ?? false;
  }

  Future<void> _pickAndSendImage() async {
    try {
      // Chọn nguồn ảnh
      final source = await _showImageSourceDialog();
      if (source == null) return;

      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, imageQuality: 85);
      if (picked == null) return;

      // ✅ VALIDATION: Kiểm tra file size (≤5MB theo proposal)
      const maxFileSize = 5 * 1024 * 1024; // 5MB
      final fileSize = await picked.length();
      if (fileSize > maxFileSize) {
        if (!mounted) return;
        final sizeMB = (fileSize / (1024 * 1024)).toStringAsFixed(2);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ảnh quá lớn (${sizeMB}MB). Giới hạn: 5MB/tệp'),
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      // Preview và xác nhận trước khi upload
      final confirmed = await _showImagePreviewDialog(picked.path, picked.name, fileSize);
      if (!confirmed || !mounted) return;

      if (!AppConfig.cloudinaryEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chưa cấu hình Cloudinary')));
        return;
      }
      
      setState(() => _isUploading = true);
      String? url;
      final req = http.MultipartRequest('POST', Uri.parse(AppConfig.cloudinaryUploadUrl()));
      req.fields['upload_preset'] = AppConfig.cloudinaryUploadPreset;
      req.fields['folder'] = AppConfig.cloudinaryFolder;
      req.files.add(await http.MultipartFile.fromPath('file', picked.path, filename: picked.name));
      final resp = await req.send();
      final body = await resp.stream.bytesToString();
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final Map<String, dynamic> j = (body.isNotEmpty) ? Map<String, dynamic>.from(jsonDecode(body)) : {};
        url = (j['secure_url'] ?? j['url'])?.toString();
      } else {
        if (!mounted) return;
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload ảnh thất bại: $body')));
        return;
      }
      if (url != null && url.isNotEmpty) {
        final msg = {
          'senderId': widget.senderId,
          'senderName': widget.senderName,
          'imageUrl': url,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };
        await chatRef.push().set(msg);
        await _notifyRecipient('');
      }
      setState(() => _isUploading = false);
    } catch (e) {
      setState(() => _isUploading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi chọn ảnh: $e')));
    }
  }

  // Preview file trước khi upload
  Future<bool> _showFilePreviewDialog(String fileName, int fileSize, String? extension) async {
    final sizeMB = (fileSize / (1024 * 1024)).toStringAsFixed(2);
    final icon = extension == 'pdf' 
        ? Icons.picture_as_pdf_rounded 
        : Icons.insert_drive_file_rounded;
    final color = extension == 'pdf' 
        ? Colors.red 
        : const Color(0xFF0EA5E9);
    
    return await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Xem trước file',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 20),
              Icon(icon, size: 64, color: color),
              const SizedBox(height: 16),
              Text(
                fileName,
                style: const TextStyle(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                maxLines: 2,
              ),
              const SizedBox(height: 8),
              Text(
                'Kích thước: $sizeMB MB',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Hủy'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0EA5E9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Gửi'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ) ?? false;
  }

  Future<void> _pickAndSendFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(withReadStream: true);
      if (result == null || result.files.isEmpty) return;
      final f = result.files.first;
      if (f.path == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không truy cập được file đã chọn')));
        return;
      }

      // ✅ VALIDATION: Kiểm tra file size (≤5MB theo proposal)
      const maxFileSize = 5 * 1024 * 1024; // 5MB
      final fileSize = f.size ?? 0;
      if (fileSize > maxFileSize) {
        if (!mounted) return;
        final sizeMB = (fileSize / (1024 * 1024)).toStringAsFixed(2);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File quá lớn (${sizeMB}MB). Giới hạn: 5MB/tệp'),
            duration: const Duration(seconds: 4),
          ),
        );
        return;
      }

      // ✅ VALIDATION: Kiểm tra MIME type (JPG/PNG/PDF)
      final fileExtension = f.extension?.toLowerCase() ?? '';
      final allowedExtensions = ['jpg', 'jpeg', 'png', 'pdf'];
      final isValidType = (f.extension != null && allowedExtensions.contains(fileExtension)) ||
          (f.extension == null && f.name.toLowerCase().endsWith('.pdf'));
      
      if (!isValidType) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File không được hỗ trợ. Chỉ chấp nhận: JPG, PNG, PDF'),
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }

      // Preview và xác nhận
      final confirmed = await _showFilePreviewDialog(f.name, fileSize, fileExtension);
      if (!confirmed || !mounted) return;

      if (!AppConfig.cloudinaryEnabled) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Chưa cấu hình Cloudinary')));
        return;
      }
      
      setState(() => _isUploading = true);
      String? url;
      final req = http.MultipartRequest('POST', Uri.parse(AppConfig.cloudinaryUploadUrl()));
      req.fields['upload_preset'] = AppConfig.cloudinaryUploadPreset;
      req.fields['folder'] = AppConfig.cloudinaryFolder;
      req.files.add(await http.MultipartFile.fromPath('file', f.path!, filename: f.name));
      final resp = await req.send();
      final body = await resp.stream.bytesToString();
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final Map<String, dynamic> j = (body.isNotEmpty) ? Map<String, dynamic>.from(jsonDecode(body)) : {};
        url = (j['secure_url'] ?? j['url'])?.toString();
      } else {
        if (!mounted) return;
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload tệp thất bại: $body')));
        return;
      }
      if (url != null && url.isNotEmpty) {
        final msg = {
          'senderId': widget.senderId,
          'senderName': widget.senderName,
          'fileUrl': url,
          'fileName': f.name,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };
        await chatRef.push().set(msg);
        await _notifyRecipient('');
      }
      setState(() => _isUploading = false);
    } catch (e) {
      setState(() => _isUploading = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi chọn tệp: $e')));
    }
  }

  // Helper: Format timestamp
  String _formatTime(dynamic ts) {
    if (ts == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts is int ? ts : int.tryParse(ts.toString()) ?? 0);
    return DateFormat('HH:mm').format(dt);
  }

  // Helper: Format date for separator
  String _formatDate(dynamic ts) {
    if (ts == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts is int ? ts : int.tryParse(ts.toString()) ?? 0);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final msgDate = DateTime(dt.year, dt.month, dt.day);
    
    if (msgDate == today) return 'Hôm nay';
    if (msgDate == yesterday) return 'Hôm qua';
    return DateFormat('dd/MM/yyyy').format(dt);
  }

  // Helper: Check if should show date separator
  bool _shouldShowDateSeparator(int index) {
    if (index == 0) return true;
    final current = _messages[index];
    final previous = _messages[index - 1];
    final currentDate = DateTime.fromMillisecondsSinceEpoch(
      current['timestamp'] is int ? current['timestamp'] : int.tryParse(current['timestamp'].toString()) ?? 0
    );
    final previousDate = DateTime.fromMillisecondsSinceEpoch(
      previous['timestamp'] is int ? previous['timestamp'] : int.tryParse(previous['timestamp'].toString()) ?? 0
    );
    return currentDate.day != previousDate.day ||
           currentDate.month != previousDate.month ||
           currentDate.year != previousDate.year;
  }

  // Helper: Check if should show sender name/avatar (group messages)
  bool _shouldShowSenderInfo(int index) {
    if (index == 0) return true;
    final current = _messages[index];
    final previous = _messages[index - 1];
    final currentSender = current['senderId']?.toString() ?? '';
    final previousSender = previous['senderId']?.toString() ?? '';
    if (currentSender != previousSender) return true;
    
    // Also show if time gap > 5 minutes
    final currentTs = current['timestamp'] is int ? current['timestamp'] : int.tryParse(current['timestamp'].toString()) ?? 0;
    final previousTs = previous['timestamp'] is int ? previous['timestamp'] : int.tryParse(previous['timestamp'].toString()) ?? 0;
    return (currentTs - previousTs) > 5 * 60 * 1000; // 5 minutes
  }

  // Parse userId từ senderId (có thể là "doctor_123" hoặc "patient_123" hoặc "123")
  int? _parseUserIdFromSenderId(String senderId) {
    // Thử parse trực tiếp
    final directId = int.tryParse(senderId);
    if (directId != null) return directId;
    
    // Thử parse từ format "doctor_123" hoặc "patient_123"
    final match = RegExp(r'(?:doctor|patient)_(\d+)').firstMatch(senderId);
    if (match != null) {
      return int.tryParse(match.group(1) ?? '');
    }
    
    return null;
  }

  // Load avatar của recipient
  Future<void> _loadRecipientAvatar() async {
    try {
      final toUserId = widget.toUserId ?? _fallbackToUserId;
      if (toUserId == null || toUserId == 0) return;
      
      final jwt = SessionService.I.jwt;
      if (jwt == null || jwt.isEmpty) return;
      
      final apiClient = ApiClient(jwt: jwt);
      final response = await apiClient.get('/users/$toUserId');
      if (response.statusCode == 200 && mounted) {
        final userData = jsonDecode(response.body) as Map<String, dynamic>;
        final avatar = userData['avatar']?.toString();
        if (avatar != null && avatar.isNotEmpty) {
          setState(() {
            _recipientAvatar = avatar;
          });
        }
      }
    } catch (e) {
      // Silent fail
    }
  }

  // Load avatar của sender
  Future<void> _loadSenderAvatar(String senderId) async {
    try {
      if (_senderAvatars.containsKey(senderId)) return; // Đã load rồi
      
      final userId = _parseUserIdFromSenderId(senderId);
      if (userId == null) return;
      
      final jwt = SessionService.I.jwt;
      if (jwt == null || jwt.isEmpty) return;
      
      final apiClient = ApiClient(jwt: jwt);
      final response = await apiClient.get('/users/$userId');
      if (response.statusCode == 200 && mounted) {
        final userData = jsonDecode(response.body) as Map<String, dynamic>;
        final avatar = userData['avatar']?.toString();
        setState(() {
          _senderAvatars[senderId] = avatar;
        });
      }
    } catch (e) {
      // Silent fail
    }
  }

  // Build avatar widget
  Widget _buildAvatar(String senderId) {
    final avatar = _senderAvatars[senderId];
    
    return FutureBuilder<String>(
      future: AppConfig.socketBase(),
      builder: (context, snapshot) {
        final baseUrl = snapshot.data ?? '';
        
        return Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: avatar == null || avatar.isEmpty
                ? const LinearGradient(
                    colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                  )
                : null,
          ),
          child: avatar != null && avatar.isNotEmpty
              ? ClipOval(
                  child: Image.network(
                    avatar.startsWith('http://') || avatar.startsWith('https://')
                        ? avatar
                        : '$baseUrl${avatar.startsWith('/') ? avatar : '/$avatar'}',
                    width: 32,
                    height: 32,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                        ),
                      ),
                      child: const Icon(Icons.person, color: Colors.white, size: 18),
                    ),
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                          ),
                        ),
                        child: const Center(
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                )
              : const Icon(Icons.person, color: Colors.white, size: 18),
        );
      },
    );
  }

  @override
  void dispose() {
    // Hủy lắng nghe để tránh rò rỉ tài nguyên khi rời màn hình
    _chatSubscription?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        title: const Text(
          'Chat',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: Color(0xFF0F172A),
          ),
        ),
        iconTheme: const IconThemeData(color: Color(0xFF0F172A)),
      ),
      body: Column(
        children: [
          // Upload indicator
          if (_isUploading)
            Container(
              padding: const EdgeInsets.all(12),
              color: const Color(0xFF0EA5E9).withOpacity(0.1),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Đang tải lên...',
                    style: TextStyle(
                      color: Color(0xFF0EA5E9),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          // Danh sách tin nhắn
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF0EA5E9).withOpacity(0.1),
                          ),
                          child: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 48,
                            color: Color(0xFF0EA5E9),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Chưa có tin nhắn',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Bắt đầu cuộc trò chuyện ngay',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final senderId = msg['senderId']?.toString() ?? '';
                      final isMe = senderId == widget.senderId;
                      final sender = (msg['senderName'] != null &&
                                      (msg['senderName'] as String).trim().isNotEmpty)
                          ? msg['senderName']
                          : 'Không rõ';
                      final String? imageUrl = (msg['imageUrl'] as String?);
                      final String? fileUrl = (msg['fileUrl'] as String?);
                      final String? fileName = msg['fileName']?.toString();
                      final showDateSeparator = _shouldShowDateSeparator(index);
                      final showSenderInfo = _shouldShowSenderInfo(index);

                      return Column(
                        children: [
                          // Date separator
                          if (showDateSeparator)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  _formatDate(msg['timestamp']),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ),
                          // Message bubble
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: index < _messages.length - 1 && 
                                      _shouldShowSenderInfo(index + 1) ? 12 : 4,
                            ),
                            child: Row(
                              mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                // Avatar (chỉ hiện khi showSenderInfo và không phải tin của mình)
                                if (!isMe && showSenderInfo) ...[
                                  _buildAvatar(senderId),
                                  const SizedBox(width: 8),
                                ] else if (!isMe) ...[
                                  const SizedBox(width: 40), // Spacer để align với avatar
                                ],
                                // Message bubble
                                Flexible(
                                  child: Container(
                                    constraints: BoxConstraints(
                                      maxWidth: MediaQuery.of(context).size.width * 0.7,
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      gradient: isMe
                                          ? const LinearGradient(
                                              colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                                            )
                                          : null,
                                      color: isMe ? null : Colors.white,
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(20),
                                        topRight: const Radius.circular(20),
                                        bottomLeft: Radius.circular(isMe ? 20 : 4),
                                        bottomRight: Radius.circular(isMe ? 4 : 20),
                                      ),
                                      border: isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
                                      boxShadow: [
                                        BoxShadow(
                                          color: isMe
                                              ? const Color(0xFF0EA5E9).withOpacity(0.2)
                                              : Colors.black.withOpacity(0.04),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                      children: [
                                        // Sender name (chỉ hiện khi showSenderInfo)
                                        if (!isMe && showSenderInfo) ...[
                                          Text(
                                            sender,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13,
                                              color: Color(0xFF0EA5E9),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                        ],
                                        // Text message
                                        if ((msg['text'] ?? '').toString().isNotEmpty)
                                          Text(
                                            msg['text'] ?? '',
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: isMe ? Colors.white : const Color(0xFF0F172A),
                                              height: 1.4,
                                            ),
                                          ),
                                        // Image
                                        if (imageUrl != null && imageUrl.isNotEmpty) ...[
                                          if ((msg['text'] ?? '').toString().isNotEmpty) const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(12),
                                            child: Image.network(
                                              imageUrl,
                                              width: 220,
                                              height: 220,
                                              fit: BoxFit.cover,
                                              loadingBuilder: (context, child, loadingProgress) {
                                                if (loadingProgress == null) return child;
                                                return Container(
                                                  width: 220,
                                                  height: 220,
                                                  color: const Color(0xFFF8FAFC),
                                                  child: const Center(
                                                    child: CircularProgressIndicator(strokeWidth: 2),
                                                  ),
                                                );
                                              },
                                              errorBuilder: (_, __, ___) => Container(
                                                width: 220,
                                                height: 220,
                                                color: const Color(0xFFF8FAFC),
                                                child: const Icon(Icons.broken_image, color: Color(0xFF94A3B8)),
                                              ),
                                            ),
                                          ),
                                        ],
                                        // File
                                        if (fileUrl != null && fileUrl.isNotEmpty) ...[
                                          if ((msg['text'] ?? '').toString().isNotEmpty || imageUrl != null)
                                            const SizedBox(height: 8),
                                          InkWell(
                                            onTap: () => launchUrlString(fileUrl, mode: LaunchMode.externalApplication),
                                            borderRadius: BorderRadius.circular(10),
                                            child: Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: isMe
                                                    ? Colors.white.withOpacity(0.2)
                                                    : const Color(0xFFF8FAFC),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.insert_drive_file_rounded,
                                                    size: 20,
                                                    color: isMe ? Colors.white : const Color(0xFF0EA5E9),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Flexible(
                                                    child: Text(
                                                      fileName ?? 'Tệp đính kèm',
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: isMe ? Colors.white : const Color(0xFF0F172A),
                                                        fontWeight: FontWeight.w600,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Icon(
                                                    Icons.download_rounded,
                                                    size: 18,
                                                    color: isMe ? Colors.white : const Color(0xFF0EA5E9),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 6),
                                        // Timestamp
                                        Text(
                                          _formatTime(msg['timestamp']),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isMe
                                                ? Colors.white.withOpacity(0.8)
                                                : const Color(0xFF94A3B8),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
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
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
            child: SafeArea(
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: 'Gửi ảnh',
                      onPressed: _isUploading ? null : _pickAndSendImage,
                      icon: const Icon(Icons.image_outlined, color: Color(0xFF0EA5E9)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      tooltip: 'Gửi tệp',
                      onPressed: _isUploading ? null : _pickAndSendFile,
                      icon: const Icon(Icons.attach_file_rounded, color: Color(0xFF0EA5E9)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: TextField(
                        controller: _controller,
                        decoration: const InputDecoration(
                          hintText: 'Nhập tin nhắn...',
                          hintStyle: TextStyle(color: Color(0xFF94A3B8)),
                          contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) {
                          final text = _controller.text.trim();
                          if (text.isNotEmpty) {
                            sendMessage(text);
                          }
                        },
                        maxLines: null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0EA5E9).withOpacity(0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded, color: Colors.white),
                      onPressed: () {
                        final text = _controller.text.trim();
                        if (text.isNotEmpty) {
                          sendMessage(text);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

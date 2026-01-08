import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;           // Dùng để biết đang chạy Android/iOS hay desktop

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app_config.dart';           // Tự động chọn base URL theo môi trường (máy ảo/thật)
import '../../services/realtime_service.dart'; // Socket.IO wrapper để join room & nghe sự kiện
import '../../models/appointment.dart';
import '../../utils/format.dart';

class PaymentScreen extends StatefulWidget {
  final Appointment appt;        // Lịch hẹn hiện tại (chứa doctor, amount...)

  final String? backendBaseUrl;  // Cho phép truyền baseUrl tùy ý (ưu tiên hơn AppConfig)
  final String? jwt;             // JWT nếu muốn gọi API kèm Authorization

  const PaymentScreen({
    super.key,
    required this.appt,
    this.backendBaseUrl,
    this.jwt,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  // --- PayOS QR Code ---
  String? _payOSCheckoutUrl;     // Checkout URL từ payOS
  String? _payOSQrImageUrl;      // URL của QR code image từ trang checkout
  WebViewController? _webViewController; // WebView controller để load trang checkout

  // --- Realtime (Socket.IO) ---
  RealtimeService? _rt;          // Kết nối socket namespace /realtime
  VoidCallback? _connListener;   // Lắng nghe trạng thái kết nối để join lại phòng sau reconnect

  // --- Polling dự phòng ---
  Timer? _pollTimer;             // Nếu socket lỗi, mỗi 4s gọi REST để kiểm tra trạng thái thanh toán

  // --- UI state ---
  bool _creatingPayOSLink = false; // Đang tạo payment link với payOS

  late String _baseUrl;          // Base URL cho Socket.IO (không có /api)
  late String _apiBaseUrl;       // Base URL cho HTTP API (có /api)
  bool _baseReady = false;       // Chỉ cho phép gọi API khi baseUrl đã sẵn sàng

  @override
  void initState() {
    super.initState();
    // Khởi tạo base URL -> tự động tạo QR payOS -> bật realtime -> bật polling
    _initBaseUrl().then((_) {
      _setupRealtime();
      _startPollingFallback();
      if (mounted) {
        setState(() => _baseReady = true);
        // Tự động tạo QR code payOS khi vào màn hình
        _createPayOSLink();
      }
    });
  }

  /// Xác định base URL theo thứ tự ưu tiên:
  /// 1) backendBaseUrl (truyền vào)
  /// 2) AppConfig.apiBase() (máy ảo Android dùng 10.0.2.2, máy thật dùng IP LAN)
  /// 3) Fallback localhost:3000
  Future<void> _initBaseUrl() async {
    // 1) Ưu tiên tham số truyền vào
    final fromParam = widget.backendBaseUrl?.trim();
    if (fromParam != null && fromParam.isNotEmpty) {
      _baseUrl = fromParam.replaceAll(RegExp(r'\/+$'), '');
      _apiBaseUrl = '$fromParam/api'.replaceAll(RegExp(r'\/+$'), '');
      debugPrint('[Payment] baseUrl(fromParam) = $_baseUrl');
      return;
    }

    // 2) Dùng AppConfig
    try {
      final socketBase = (await AppConfig.socketBase()).trim();
      final apiBase = (await AppConfig.apiBase()).trim();
      if (socketBase.isNotEmpty && apiBase.isNotEmpty) {
        _baseUrl = socketBase.replaceAll(RegExp(r'\/+$'), '');
        _apiBaseUrl = apiBase.replaceAll(RegExp(r'\/+$'), '');
        debugPrint('[Payment] socketBase = $_baseUrl, apiBase = $_apiBaseUrl');
        return;
      }
    } catch (_) {}

    // 3) Fallback cuối (tuỳ nền tảng)
    if (Platform.isAndroid) {
      _baseUrl = 'http://10.0.2.2:3000';  // Android emulator → host machine
    } else if (Platform.isIOS) {
      _baseUrl = 'http://localhost:3000'; // iOS simulator
    } else {
      _baseUrl = 'http://localhost:3000'; // Desktop/web dev server
    }
    _apiBaseUrl = '$_baseUrl/api';
    debugPrint('[Payment] baseUrl(fallback) = $_baseUrl, apiBase = $_apiBaseUrl');
  }

  @override
  void dispose() {
    // Clean up polling + realtime listeners
    _pollTimer?.cancel();
    if (_rt != null && _connListener != null) {
      _rt!.isConnected.removeListener(_connListener!);
    }
    _rt?.dispose();
    super.dispose();
  }


  /// Kết nối Socket.IO và join vào room "appointment:{id}".
  /// Khi BE emit 'appointment.payment_updated' với trạng thái PAID → đóng màn và trả data cập nhật.
  void _setupRealtime() {
    try {
      _rt = RealtimeService(baseUrl: _baseUrl, namespace: '/realtime');
      _rt!.connect(jwt: widget.jwt); // Nếu có JWT thì set Auth header (server có thể verify)

      // Lắng nghe event payment_updated từ BE
      _rt!.onPaymentUpdated((payload) {
        debugPrint('[RT] payment_updated: $payload');
        final apptId = payload['id']?.toString();
        final status = payload['paymentStatus']?.toString();
        if (apptId == widget.appt.id && status == 'PAID') {
          _onPaidAndClose(paymentRef: payload['paymentRef']?.toString());
        }
      });

      // Khi socket connected (kể cả sau reconnect) → join lại room
      _connListener = () {
        if (_rt!.isConnected.value) {
          final rooms = ['appointment:${widget.appt.id}'];
          _rt!.joinRooms(rooms);
        }
      };
      _rt!.isConnected.addListener(_connListener!);
    } catch (e) {
      debugPrint('[RT] setup error: $e');
    }
  }

  /// Polling dự phòng: mỗi 4s gọi GET /appointments/{id}
  /// Nếu thấy paymentStatus = PAID thì cũng đóng màn như realtime.
  void _startPollingFallback() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (!mounted) return;
      try {
        final uri = Uri.parse('$_apiBaseUrl/appointments/${widget.appt.id}');
        final headers = <String, String>{'Content-Type': 'application/json'};
        if (widget.jwt != null && widget.jwt!.isNotEmpty) {
          headers['Authorization'] = 'Bearer ${widget.jwt}';
        }
        final res = await http.get(uri, headers: headers);
        if (res.statusCode == 200) {
          final j = jsonDecode(res.body);
          final st = (j['paymentStatus'] ?? '').toString();
          debugPrint('[Polling] Checking payment status for appointment ${widget.appt.id}: $st');
          if (st == 'PAID') {
            debugPrint('[Polling] Payment status is PAID, closing screen');
            _onPaidAndClose(paymentRef: j['paymentRef']?.toString());
          }
        }
      } catch (e) {
        debugPrint('[Polling] Error checking payment status: $e');
      }
    });
  }

  /// Tạo payment link với payOS và hiển thị QR code trong app
  Future<void> _createPayOSLink() async {
    if (_creatingPayOSLink || !_baseReady) return;
    setState(() => _creatingPayOSLink = true);
    
    try {
      final uri = Uri.parse('$_apiBaseUrl/payment/create-link/${widget.appt.id}');
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (widget.jwt != null && widget.jwt!.isNotEmpty) {
        headers['Authorization'] = 'Bearer ${widget.jwt}';
      }

      final res = await http.post(uri, headers: headers);
      
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body);
        final checkoutUrl = data['checkoutUrl'] as String?;
        final qrCode = data['qrCode'] as String?;
        
        if (checkoutUrl != null && checkoutUrl.isNotEmpty) {
          // Lưu checkout URL
          setState(() {
            _payOSCheckoutUrl = checkoutUrl;
          });
          
          // Fetch HTML từ checkout URL để extract QR code image
          _extractQrCodeFromCheckoutPage(checkoutUrl);
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Đã tạo mã QR thanh toán. Vui lòng quét để thanh toán.'),
                duration: Duration(seconds: 2),
              ),
            );
          }
        } else {
          throw Exception('Không nhận được checkout URL từ server');
        }
      } else {
        throw Exception('HTTP ${res.statusCode}: ${res.body}');
      }
    } catch (e) {
      if (!mounted) return;
      debugPrint('Error creating PayOS link: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi tạo link thanh toán: $e')),
      );
    } finally {
      if (mounted) setState(() => _creatingPayOSLink = false);
    }
  }

  /// Extract QR code image URL từ trang checkout payOS
  Future<void> _extractQrCodeFromCheckoutPage(String checkoutUrl) async {
    try {
      // Fetch HTML từ checkout URL
      final response = await http.get(Uri.parse(checkoutUrl));
      
      if (response.statusCode == 200) {
        final html = response.body;
        
        // Tìm QR code image URL trong HTML
        // PayOS thường có QR code trong thẻ img hoặc canvas
        // Thử các pattern phổ biến:
        // 1. <img src="..." với chứa "qr" hoặc "qrcode"
        // 2. data:image/svg+xml với QR code
        // 3. Canvas với QR code được render
        
        // Pattern 1: Tìm img tag với src chứa QR code
        final imgPattern = RegExp(r'<img[^>]*src=["'']([^"'']*(?:qr|qrcode|QR|QRCode)[^"'']*)["'']', caseSensitive: false);
        final imgMatch = imgPattern.firstMatch(html);
        
        if (imgMatch != null) {
          String qrUrl = imgMatch.group(1)!;
          // Nếu là relative URL, convert thành absolute
          if (qrUrl.startsWith('/')) {
            final uri = Uri.parse(checkoutUrl);
            qrUrl = '${uri.scheme}://${uri.host}$qrUrl';
          } else if (!qrUrl.startsWith('http')) {
            final uri = Uri.parse(checkoutUrl);
            qrUrl = '${uri.scheme}://${uri.host}/$qrUrl';
          }
          
          if (mounted) {
            setState(() {
              _payOSQrImageUrl = qrUrl;
            });
            return;
          }
        }
        
        // Pattern 2: Tìm trong JavaScript code có QR code data URL
        final dataUrlPattern = RegExp(r'data:image/[^;]+;base64,[A-Za-z0-9+/=]+', caseSensitive: false);
        final dataUrlMatch = dataUrlPattern.firstMatch(html);
        
        if (dataUrlMatch != null) {
          if (mounted) {
            setState(() {
              _payOSQrImageUrl = dataUrlMatch.group(0);
            });
            return;
          }
        }
        
        // Pattern 3: Tìm QR code trong canvas hoặc SVG
        // PayOS có thể render QR code bằng canvas, cần dùng WebView với JS injection
        // Hoặc tìm API endpoint trả về QR code
        // Thử tìm pattern: /qr hoặc /qrcode trong URL
        final qrApiPattern = RegExp(r'''["']([^"']*(?:/qr|/qrcode|/api/qr)[^"']*)["']''', caseSensitive: false);
        final qrApiMatch = qrApiPattern.firstMatch(html);
        
        if (qrApiMatch != null) {
          String qrApiUrl = qrApiMatch.group(1)!;
          if (!qrApiUrl.startsWith('http')) {
            final uri = Uri.parse(checkoutUrl);
            qrApiUrl = '${uri.scheme}://${uri.host}$qrApiUrl';
          }
          
          if (mounted) {
            setState(() {
              _payOSQrImageUrl = qrApiUrl;
            });
            return;
          }
        }
        
        // Nếu không tìm thấy QR code trong HTML, sử dụng WebView với JS injection
        _setupWebViewWithQrExtraction(checkoutUrl);
      }
    } catch (e) {
      debugPrint('Error extracting QR code: $e');
      // Fallback: sử dụng WebView
      _setupWebViewWithQrExtraction(checkoutUrl);
    }
  }

  /// Setup WebView với JavaScript injection để extract QR code
  void _setupWebViewWithQrExtraction(String checkoutUrl) {
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) async {
            debugPrint('Page finished loading: $url');
            // Inject JavaScript để tìm QR code image
            try {
              final qrImageUrl = await _webViewController!.runJavaScriptReturningResult('''
                (function() {
                  // Tìm img tag có chứa QR code
                  const imgs = document.querySelectorAll('img');
                  for (let img of imgs) {
                    const src = img.src || img.getAttribute('src') || '';
                    if (src.toLowerCase().includes('qr') || src.toLowerCase().includes('qrcode')) {
                      return src;
                    }
                  }
                  
                  // Tìm canvas với QR code
                  const canvas = document.querySelector('canvas');
                  if (canvas) {
                    return canvas.toDataURL('image/png');
                  }
                  
                  // Tìm SVG với QR code
                  const svg = document.querySelector('svg');
                  if (svg) {
                    const serializer = new XMLSerializer();
                    const svgString = serializer.serializeToString(svg);
                    const base64 = btoa(unescape(encodeURIComponent(svgString)));
                    return 'data:image/svg+xml;base64,' + base64;
                  }
                  
                  return null;
                })();
              ''');
              
              if (qrImageUrl != null && qrImageUrl != 'null' && mounted) {
                final qrUrl = qrImageUrl.toString().replaceAll('"', '');
                if (qrUrl.isNotEmpty && qrUrl != 'null') {
                  setState(() {
                    _payOSQrImageUrl = qrUrl;
                  });
                }
              }
            } catch (e) {
              debugPrint('Error extracting QR from WebView: $e');
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(checkoutUrl));
    
    setState(() {}); // Trigger rebuild để hiển thị WebView
  }

  /// Gom cleanup + hiển thị SnackBar + trả Appointment đã cập nhật khi pop().
  /// Được gọi khi nhận tín hiệu PAID (qua ws/polling/patch).
  void _onPaidAndClose({String? paymentRef}) {
    _pollTimer?.cancel();
    if (_rt != null && _connListener != null) {
      _rt!.isConnected.removeListener(_connListener!);
    }
    _rt?.dispose();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thanh toán thành công')),
    );
    Navigator.pop(
      context,
      widget.appt.copyWith(
        paymentStatus: 'PAID',
        paymentRef: (paymentRef?.isEmpty ?? true) ? null : paymentRef,
      ),
    );
  }

  String _formatDateTime(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    final month = dt.month.toString().padLeft(2, '0');
    final year = dt.year;
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$day/$month/$year · $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appt;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Thanh toán')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // --- Thông tin lịch hẹn + số tiền + STK để người dùng kiểm tra ---
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bác sĩ',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${a.doctor.name} · ${a.doctor.specialty}',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.event_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lịch khám: ${_formatDateTime(a.time!)}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.payments_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Số tiền: ${a.amount == null ? "Chưa xác định" : "${formatThousands(a.amount!)} ₫"}',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.qr_code_2_outlined, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tài khoản QR: ${a.doctor.account}',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.blue),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // --- Thanh toán qua payOS (Tự động cập nhật) ---
          Card(
            color: Colors.green.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified, color: Colors.green.shade700),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Thanh toán qua PayOS',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Quét mã QR VietQR bên dưới để thanh toán. Hệ thống tự nhận tiền và cập nhật trạng thái ngay khi có chuyển khoản.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.green.shade800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  // Hiển thị QR code payOS (tự động tạo khi vào màn hình)
                  if (_creatingPayOSLink)
                    Container(
                      width: 280,
                      height: 280,
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            'Đang tạo mã QR...',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    )
                  else if (_payOSCheckoutUrl != null)
                    Column(
                      children: [
                        // Hiển thị QR code image nếu đã extract được
                        if (_payOSQrImageUrl != null)
                  Container(
                    width: 280,
                    height: 280,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.outlineVariant),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                            child: Image.network(
                              _payOSQrImageUrl!,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) {
                                // Nếu không load được image, hiển thị WebView
                                if (_webViewController != null) {
                                  return ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: WebViewWidget(controller: _webViewController!),
                                  );
                                }
                                return const Center(child: Text('Không thể tải QR code'));
                              },
                            ),
                          )
                        // Hoặc hiển thị WebView nếu chưa extract được QR code
                        else if (_webViewController != null)
                          Container(
                            width: double.infinity,
                            height: 500,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: cs.outlineVariant),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: WebViewWidget(controller: _webViewController!),
                              ),
                            ),
                  const SizedBox(height: 12),
                        Text(
                          _payOSQrImageUrl != null
                              ? 'Quét mã để thanh toán'
                              : 'Quét mã QR VietQR trên trang để thanh toán',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: Colors.green.shade700,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _payOSCheckoutUrl!));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã sao chép link thanh toán')),
                          );
                        },
                        icon: const Icon(Icons.copy_all),
                        label: const Text('Sao chép link'),
                      ),
                      ],
                    )
                  else
                    Container(
                      width: 280,
                      height: 280,
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, color: Colors.red, size: 48),
                          const SizedBox(height: 16),
                          Text(
                            'Không thể tạo mã QR.\nVui lòng thử lại.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.red,
                            ),
                          ),
                          const SizedBox(height: 12),
                      FilledButton.icon(
                            onPressed: _baseReady ? _createPayOSLink : null,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Thử lại'),
                      ),
                    ],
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

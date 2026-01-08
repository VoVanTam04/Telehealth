
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';

class VideoRoomScreen extends StatefulWidget {
  const VideoRoomScreen({Key? key}) : super(key: key);

  @override
  State<VideoRoomScreen> createState() => _VideoRoomScreenState();
}

class _VideoRoomScreenState extends State<VideoRoomScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  MediaStream? _localStream;
  bool _cameraReady = false;
  bool _micEnabled = true;
  bool _camEnabled = true;

  RTCPeerConnection? _peerConnection;
  WebSocketChannel? _ws;
  String _roomId = 'test-room'; // Có thể truyền từ ngoài vào nếu muốn
  bool _isCaller = false;

  @override
  void initState() {
    super.initState();
    _initWebRTCCamera();
    _remoteRenderer.initialize(); // Chuẩn bị remote renderer (chưa có stream)

    _connectSignaling();
  }
  void _connectSignaling() {
    _ws = WebSocketChannel.connect(Uri.parse('ws://localhost:3001'));
    _ws!.stream.listen(_onSignalMessage);
    // Gửi join room, server sẽ trả về số lượng peer trong phòng
    _ws!.sink.add(jsonEncode({'room': _roomId, 'type': 'join'}));
  }

  void _onSignalMessage(dynamic message) async {
    final data = jsonDecode(message);
    final type = data['type'];
    final payload = data['payload'];
    if (type == 'offer') {
      await _createPeerConnection();
      await _peerConnection!.setRemoteDescription(RTCSessionDescription(payload['sdp'], payload['type']));
      final answer = await _peerConnection!.createAnswer();
      await _peerConnection!.setLocalDescription(answer);
      _sendSignal('answer', answer.toMap());
    } else if (type == 'answer') {
      await _peerConnection?.setRemoteDescription(RTCSessionDescription(payload['sdp'], payload['type']));
    } else if (type == 'candidate') {
      await _peerConnection?.addCandidate(RTCIceCandidate(payload['candidate'], payload['sdpMid'], payload['sdpMLineIndex']));
    } else if (type == 'peers') {
      // Server gửi về số lượng peer trong phòng sau khi join
      final count = payload['count'] ?? 1;
      // Nếu là người thứ 2 vào phòng, tự động gọi startCall
      if (count == 2 && _peerConnection == null) {
        await Future.delayed(const Duration(milliseconds: 500));
        startCall();
      }
    }
  }

  void _sendSignal(String type, dynamic payload) {
    _ws?.sink.add(jsonEncode({'room': _roomId, 'type': type, 'payload': payload}));
  }

  Future<void> _createPeerConnection() async {
    if (_peerConnection != null) return;
    final config = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ]
    };
    _peerConnection = await createPeerConnection(config);
    if (_localStream != null) {
      _localStream!.getTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
      });
    }
    _peerConnection!.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        _remoteRenderer.srcObject = event.streams[0];
      }
    };
    _peerConnection!.onIceCandidate = (candidate) {
      if (candidate != null) {
        _sendSignal('candidate', candidate.toMap());
      }
    };
  }

  // Khi đã sẵn sàng, gọi hàm này để tạo offer (người gọi đầu tiên)
  Future<void> startCall() async {
    _isCaller = true;
    await _createPeerConnection();
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    _sendSignal('offer', offer.toMap());
  }

  Future<void> _initWebRTCCamera() async {
    await _localRenderer.initialize();
    final mediaConstraints = {
      'audio': _micEnabled,
      'video': _camEnabled ? {'facingMode': 'user'} : false,
    };
    try {
      final stream = await navigator.getUserMedia(mediaConstraints);
      _localRenderer.srcObject = stream;
      setState(() {
        _localStream = stream;
        _cameraReady = true;
      });
      // Nếu là caller, có thể tự động gọi startCall() ở đây hoặc khi user bấm nút "Bắt đầu gọi"
    } catch (e) {
      print('Camera error: $e');
      setState(() {
        _cameraReady = false;
      });
    }
  }

  void _toggleMic() {
    if (_localStream != null) {
      for (var track in _localStream!.getAudioTracks()) {
        track.enabled = !_micEnabled;
      }
      setState(() {
        _micEnabled = !_micEnabled;
      });
    }
  }

  void _toggleCam() {
    if (_localStream != null) {
      for (var track in _localStream!.getVideoTracks()) {
        track.enabled = !_camEnabled;
      }
      setState(() {
        _camEnabled = !_camEnabled;
      });
    }
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    _localStream?.dispose();
    _peerConnection?.close();
    _ws?.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phòng khám video')),
      body: _cameraReady
          ? Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1.0,
                          child: RTCVideoView(_localRenderer, mirror: true),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1.0,
                          child: RTCVideoView(_remoteRenderer),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: Icon(_micEnabled ? Icons.mic : Icons.mic_off),
                        onPressed: _toggleMic,
                        tooltip: _micEnabled ? 'Tắt mic' : 'Bật mic',
                      ),
                      const SizedBox(width: 32),
                      IconButton(
                        icon: Icon(_camEnabled ? Icons.videocam : Icons.videocam_off),
                        onPressed: _toggleCam,
                        tooltip: _camEnabled ? 'Tắt camera' : 'Bật camera',
                      ),
                      const SizedBox(width: 32),
                      ElevatedButton(
                        onPressed: _cameraReady && _peerConnection == null ? startCall : null,
                        child: const Text('Bắt đầu gọi'),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : const Center(child: CircularProgressIndicator()),
    );
  }
}
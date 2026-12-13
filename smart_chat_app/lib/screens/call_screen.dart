// File này hiển thị màn hình Đang gọi 1-1 cho cả Gọi thoại và Gọi video:
// - Gọi thoại: Avatar, trạng thái/đồng hồ, Tắt mic, Loa ngoài, Kết thúc.
// - Gọi video: Video đối phương toàn màn hình, khung tự xem (PiP),
//   Tắt mic, Tắt camera, Đảo camera trước/sau, Loa ngoài, Kết thúc.

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/call_service.dart';
import '../utils/constants.dart';

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final CallService _callService = CallService();

  @override
  void initState() {
    super.initState();
    _callService.addListener(_onCallStateChanged);
  }

  @override
  void dispose() {
    _callService.removeListener(_onCallStateChanged);
    super.dispose();
  }

  void _onCallStateChanged() {
    if (!mounted) return;
    setState(() {});
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final hours = d.inHours.toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  String _statusText() {
    switch (_callService.status) {
      case CallStatus.outgoingRinging:
        return 'Đang đổ chuông...';
      case CallStatus.connecting:
        return _callService.isVideoCall
            ? 'Đang kết nối video...'
            : 'Đang kết nối âm thanh...';
      case CallStatus.inCall:
        return _formatDuration(_callService.callDuration);
      case CallStatus.incomingRinging:
        return 'Cuộc gọi đến...';
      case CallStatus.ended:
      case CallStatus.idle:
        return _callService.endReason ?? 'Cuộc gọi đã kết thúc';
    }
  }

  Future<void> _handleHangUp() async {
    await _callService.hangUp();
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: _callService.isVideoCall
          ? _buildVideoCallScaffold()
          : _buildVoiceCallScaffold(),
    );
  }

  // ==========================================
  // [GIAO DIỆN 1] Màn hình Gọi Thoại 1-1
  // ==========================================
  Widget _buildVoiceCallScaffold() {
    final String peerName = _callService.peerName;
    final String firstLetter =
        peerName.isNotEmpty ? peerName[0].toUpperCase() : '?';

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                children: [
                  const SizedBox(height: 20),
                  const Text(
                    'Cuộc gọi thoại 1-1',
                    style: TextStyle(color: Colors.white54, fontSize: 14),
                  ),
                  const SizedBox(height: 36),
                  CircleAvatar(
                    radius: 56,
                    backgroundColor: AppColors.primary.withOpacity(0.25),
                    child: Text(
                      firstLetter,
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    peerName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _callService.status == CallStatus.inCall
                          ? Colors.green.withOpacity(0.2)
                          : Colors.white10,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      _statusText(),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: _callService.status == CallStatus.inCall
                            ? Colors.greenAccent
                            : Colors.white70,
                      ),
                    ),
                  ),
                  // Widget 1x1 ẩn để Chrome Web phát âm thanh WebRTC ổn định
                  SizedBox(
                    width: 1,
                    height: 1,
                    child: RTCVideoView(_callService.remoteRenderer),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildControlButton(
                      icon: _callService.isMicMuted ? Icons.mic_off : Icons.mic,
                      label: _callService.isMicMuted ? 'Bật mic' : 'Tắt mic',
                      isActive: _callService.isMicMuted,
                      onTap: _callService.toggleMuteMic,
                    ),
                    Column(
                      children: [
                        FloatingActionButton.large(
                          heroTag: 'btn_end_active_voice_call',
                          backgroundColor: Colors.red,
                          onPressed: _handleHangUp,
                          child: const Icon(Icons.call_end, color: Colors.white, size: 32),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Kết thúc',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                    _buildControlButton(
                      icon: _callService.isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                      label: 'Loa ngoài',
                      isActive: _callService.isSpeakerOn,
                      onTap: _callService.toggleSpeaker,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // [GIAO DIỆN 2] Màn hình Gọi Video 1-1
  // ==========================================
  Widget _buildVideoCallScaffold() {
    final String peerName = _callService.peerName;
    final String firstLetter =
        peerName.isNotEmpty ? peerName[0].toUpperCase() : '?';
    final bool isConnected = _callService.status == CallStatus.inCall;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // 1. Nền toàn màn hình: Video đối phương (khi đã kết nối) hoặc Camera bản thân (khi đang đổ chuông)
          Positioned.fill(
            child: isConnected
                ? RTCVideoView(
                    _callService.remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!_callService.isCameraOff)
                        RTCVideoView(
                          _callService.localRenderer,
                          mirror: _callService.isFrontCamera,
                          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        ),
                      Container(color: Colors.black.withOpacity(0.55)),
                      // Giữ remoteRenderer mount sẵn để không lỡ frame đầu trên Web
                      Positioned(
                        left: 0,
                        top: 0,
                        child: SizedBox(
                          width: 1,
                          height: 1,
                          child: RTCVideoView(_callService.remoteRenderer),
                        ),
                      ),
                    ],
                  ),
          ),

          // 2. Khi chưa vào cuộc gọi: hiển thị Avatar & trạng thái ở giữa màn hình
          if (!isConnected)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 52,
                    backgroundColor: AppColors.primary.withOpacity(0.35),
                    child: Text(
                      firstLetter,
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    peerName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _statusText(),
                    style: const TextStyle(fontSize: 15, color: Colors.white70),
                  ),
                ],
              ),
            ),

          // 3. Thanh thông tin phía trên (Tên đối phương + Đồng hồ)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.videocam,
                            color: isConnected ? Colors.greenAccent : Colors.white70,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                peerName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                _statusText(),
                                style: TextStyle(
                                  color: isConnected ? Colors.greenAccent : Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Khung tự xem camera bản thân (PiP) góc trên bên phải khi đang nói chuyện
          if (isConnected)
            Positioned(
              top: 76,
              right: 16,
              child: SafeArea(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 112,
                    height: 158,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F2937),
                      border: Border.all(color: Colors.white54, width: 1.5),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: _callService.isCameraOff
                        ? const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.videocam_off, color: Colors.white70, size: 28),
                                SizedBox(height: 6),
                                Text(
                                  'Đã tắt cam',
                                  style: TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                              ],
                            ),
                          )
                        : RTCVideoView(
                            _callService.localRenderer,
                            mirror: _callService.isFrontCamera,
                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                          ),
                  ),
                ),
              ),
            ),

          // 5. Thanh điều khiển phía dưới: Mic, Camera, Đảo cam, Loa ngoài, Kết thúc
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildCompactVideoButton(
                      icon: _callService.isMicMuted ? Icons.mic_off : Icons.mic,
                      label: _callService.isMicMuted ? 'Bật mic' : 'Tắt mic',
                      isActive: _callService.isMicMuted,
                      onTap: _callService.toggleMuteMic,
                    ),
                    _buildCompactVideoButton(
                      icon: _callService.isCameraOff ? Icons.videocam_off : Icons.videocam,
                      label: _callService.isCameraOff ? 'Bật cam' : 'Tắt cam',
                      isActive: _callService.isCameraOff,
                      onTap: _callService.toggleCamera,
                    ),
                    _buildCompactVideoButton(
                      icon: Icons.cameraswitch_rounded,
                      label: 'Đảo cam',
                      isActive: false,
                      onTap: _callService.switchCamera,
                    ),
                    _buildCompactVideoButton(
                      icon: _callService.isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                      label: 'Loa',
                      isActive: _callService.isSpeakerOn,
                      onTap: _callService.toggleSpeaker,
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(28),
                          onTap: _handleHangUp,
                          child: const CircleAvatar(
                            radius: 26,
                            backgroundColor: Colors.red,
                            child: Icon(Icons.call_end, color: Colors.white, size: 26),
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Kết thúc',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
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

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Column(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: onTap,
          child: CircleAvatar(
            radius: 28,
            backgroundColor: isActive ? Colors.white : Colors.white12,
            child: Icon(
              icon,
              color: isActive ? const Color(0xFF0F172A) : Colors.white,
              size: 26,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildCompactVideoButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: CircleAvatar(
            radius: 24,
            backgroundColor: isActive ? Colors.white : Colors.white24,
            child: Icon(
              icon,
              color: isActive ? const Color(0xFF0F172A) : Colors.white,
              size: 22,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
        ),
      ],
    );
  }
}
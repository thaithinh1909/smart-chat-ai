// File này hiển thị giao diện Cuộc gọi đến (Nghe máy / Từ chối) cho cả Thoại và Video 1-1.

import 'package:flutter/material.dart';
import '../services/call_service.dart';
import '../utils/constants.dart';

class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen({super.key});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  final CallService _callService = CallService();
  bool _isHandling = false;

  Future<void> _handleAccept() async {
    if (_isHandling) return;
    setState(() => _isHandling = true);

    final accepted = await _callService.acceptIncomingCall();
    if (!mounted) return;

    if (accepted) {
      Navigator.pushReplacementNamed(context, '/call');
    } else {
      final reason = _callService.endReason ?? 'Không thể nhận cuộc gọi lúc này.';
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reason), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _handleReject() async {
    if (_isHandling) return;
    setState(() => _isHandling = true);

    await _callService.rejectIncomingCall();
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bool isVideo = _callService.isVideoCall;
    final String callerName = _callService.peerName;
    final String firstLetter =
        callerName.isNotEmpty ? callerName[0].toUpperCase() : '?';

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF111827),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  children: [
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isVideo ? Icons.videocam : Icons.phone_in_talk,
                            color: Colors.greenAccent,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isVideo ? 'Cuộc gọi video đến...' : 'Cuộc gọi thoại đến...',
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36),
                    CircleAvatar(
                      radius: 54,
                      backgroundColor: AppColors.primary.withOpacity(0.25),
                      child: Text(
                        firstLetter,
                        style: const TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      callerName,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isVideo ? 'Smart Chat AI Video Call' : 'Smart Chat AI Voice Call',
                      style: const TextStyle(color: Colors.white54, fontSize: 14),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Nút Từ chối
                      Column(
                        children: [
                          FloatingActionButton.large(
                            heroTag: 'btn_reject_call',
                            backgroundColor: Colors.red,
                            onPressed: _isHandling ? null : _handleReject,
                            child: const Icon(Icons.call_end, color: Colors.white, size: 32),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Từ chối',
                            style: TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                        ],
                      ),
                      // Nút Nghe máy
                      Column(
                        children: [
                          FloatingActionButton.large(
                            heroTag: 'btn_accept_call',
                            backgroundColor: Colors.green,
                            onPressed: _isHandling ? null : _handleAccept,
                            child: Icon(
                              isVideo ? Icons.videocam : Icons.call,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Nghe máy',
                            style: TextStyle(color: Colors.white70, fontSize: 14),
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
    );
  }
}
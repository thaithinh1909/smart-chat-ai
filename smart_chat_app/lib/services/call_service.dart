// File này quản lý toàn bộ vòng đời cuộc gọi WebRTC (Gọi thoại & Gọi video 1-1):
// Trạng thái cuộc gọi, RTCPeerConnection, Micro, Loa ngoài, Camera và Signaling.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'socket_service.dart';

enum CallStatus {
  idle,
  outgoingRinging, // Đang gọi đi, chờ đối phương bắt máy
  incomingRinging, // Có cuộc gọi đến, đang đổ chuông
  connecting,      // Đã bắt máy, đang bắt tay WebRTC
  inCall,          // Đang nói chuyện / gọi video
  ended,           // Cuộc gọi kết thúc
}

class CallService extends ChangeNotifier {
  static final CallService _instance = CallService._internal();
  factory CallService() => _instance;
  CallService._internal();

  final SocketService _socketService = SocketService();

  // Renderer phát âm thanh & video trên cả Chrome Web lẫn điện thoại Android
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  bool _renderersInitialized = false;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  final List<RTCIceCandidate> _pendingRemoteCandidates = [];
  bool _remoteDescriptionSet = false;

  CallStatus _status = CallStatus.idle;
  String? _callId;
  int? _peerId;
  String _peerName = 'Người dùng';
  int? _conversationId;
  String _callType = 'audio';
  bool _isCaller = false;
  bool _isMicMuted = false;
  bool _isSpeakerOn = false;
  bool _isCameraOff = false;
  bool _isFrontCamera = true;
  bool _hasRemoteVideo = false;
  String? _endReason;

  Timer? _durationTimer;
  Duration _callDuration = Duration.zero;

  // Callback báo ra UI khi có cuộc gọi đến hoặc khi cuộc gọi tự đóng
  void Function()? onShowIncomingCall;
  void Function(String? reason)? onCloseCallUi;

  CallStatus get status => _status;
  String? get callId => _callId;
  int? get peerId => _peerId;
  String get peerName => _peerName;
  int? get conversationId => _conversationId;
  String get callType => _callType;
  bool get isVideoCall => _callType == 'video';
  bool get isCaller => _isCaller;
  bool get isMicMuted => _isMicMuted;
  bool get isSpeakerOn => _isSpeakerOn;
  bool get isCameraOff => _isCameraOff;
  bool get isFrontCamera => _isFrontCamera;
  bool get hasRemoteVideo => _hasRemoteVideo;
  Duration get callDuration => _callDuration;
  String? get endReason => _endReason;

  // Cấu hình STUN Google miễn phí (chạy mượt khi 2 thiết bị dùng chung 1 mạng)
  final Map<String, dynamic> _iceConfiguration = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  Future<void> ensureRenderersInitialized() async {
    if (_renderersInitialized) return;
    await remoteRenderer.initialize();
    await localRenderer.initialize();
    _renderersInitialized = true;
  }

  /// Gọi sau SocketService.connect() để lắng nghe cuộc gọi đến ở mọi màn hình
  void bindSocketListeners() {
    _socketService.onIncomingCall((data) async {
      if (_status != CallStatus.idle) {
        final myId = _socketService.currentUserId;
        if (myId != null && data['callId'] != null) {
          _socketService.emitRejectCall(
            callId: data['callId'].toString(),
            calleeId: myId,
            reason: 'Người dùng đang bận.',
          );
        }
        return;
      }

      await ensureRenderersInitialized();

      _status = CallStatus.incomingRinging;
      _callId = data['callId']?.toString();
      _peerId = int.tryParse(data['callerId'].toString());
      _peerName = data['callerName']?.toString() ?? 'Người dùng';
      _conversationId = data['conversationId'] != null
          ? int.tryParse(data['conversationId'].toString())
          : null;
      _callType = data['callType']?.toString() == 'video' ? 'video' : 'audio';
      _isCaller = false;
      _isMicMuted = false;
      _isSpeakerOn = isVideoCall;
      _isCameraOff = false;
      _isFrontCamera = true;
      _hasRemoteVideo = false;
      _endReason = null;
      _callDuration = Duration.zero;
      notifyListeners();

      onShowIncomingCall?.call();
    });

    _socketService.onCallRinging((data) {
      if (_status == CallStatus.outgoingRinging) {
        _callId = data['callId']?.toString();
        notifyListeners();
      }
    });

    _socketService.onCallAccepted((data) async {
      if (_status != CallStatus.outgoingRinging) return;
      _callId = data['callId']?.toString() ?? _callId;
      _status = CallStatus.connecting;
      notifyListeners();

      await _startWebRtcAsCaller();
    });

    _socketService.onCallRejected((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Người nhận đã từ chối cuộc gọi.',
      );
    });

    _socketService.onCallCancelled((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Cuộc gọi đã bị hủy.',
      );
    });

    _socketService.onCallNoAnswer((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Không có người bắt máy.',
      );
    });

    _socketService.onCallBusy((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Người dùng đang có cuộc gọi khác.',
      );
    });

    _socketService.onCallUnavailable((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Người dùng hiện đang ngoại tuyến.',
      );
    });

    _socketService.onCallEnded((data) {
      _handleRemoteTermination(
        data['reason']?.toString() ?? 'Cuộc gọi đã kết thúc.',
      );
    });

    _socketService.onWebRtcOffer((data) async {
      if (_status == CallStatus.idle) return;
      final sdpMap = Map<String, dynamic>.from(data['sdp']);
      await _handleReceivedOffer(sdpMap);
    });

    _socketService.onWebRtcAnswer((data) async {
      if (_peerConnection == null) return;
      final sdpMap = Map<String, dynamic>.from(data['sdp']);
      await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(sdpMap['sdp'], sdpMap['type']),
      );
      _remoteDescriptionSet = true;
      await _flushPendingCandidates();
    });

    _socketService.onWebRtcIceCandidate((data) async {
      final candMap = Map<String, dynamic>.from(data['candidate']);
      final candidate = RTCIceCandidate(
        candMap['candidate'],
        candMap['sdpMid'],
        candMap['sdpMLineIndex'],
      );

      if (_peerConnection != null && _remoteDescriptionSet) {
        await _peerConnection!.addCandidate(candidate);
      } else {
        _pendingRemoteCandidates.add(candidate);
      }
    });
  }

  /// Bắt đầu gọi đi (audio hoặc video)
  Future<bool> startOutgoingCall({
    required int calleeId,
    required String calleeName,
    int? conversationId,
    String callType = 'audio',
  }) async {
    if (_status != CallStatus.idle) return false;

    final prefs = await SharedPreferences.getInstance();
    final myId = _socketService.currentUserId ?? prefs.getInt('user_id');
    final myName = prefs.getString('username') ?? 'Người dùng';

    if (myId == null) return false;

    await ensureRenderersInitialized();
    bindSocketListeners();

    _callType = callType == 'video' ? 'video' : 'audio';
    _isCaller = true;
    _isMicMuted = false;
    _isSpeakerOn = isVideoCall;
    _isCameraOff = false;
    _isFrontCamera = true;
    _hasRemoteVideo = false;
    _endReason = null;
    _callDuration = Duration.zero;

    if (isVideoCall) {
      try {
        await _ensureLocalMedia();
      } catch (e) {
        debugPrint('❌ Không thể mở Camera/Micro: $e');
        await _cleanupAndReset(
          'Không thể truy cập Camera/Micro. Vui lòng kiểm tra quyền thiết bị.',
        );
        return false;
      }
    }

    _status = CallStatus.outgoingRinging;
    _callId = null;
    _peerId = calleeId;
    _peerName = calleeName;
    _conversationId = conversationId;
    notifyListeners();

    _socketService.emitCallUser(
      callerId: myId,
      callerName: myName,
      calleeId: calleeId,
      conversationId: conversationId,
      callType: _callType,
    );

    return true;
  }

  /// Người nhận bấm Nghe máy
  Future<bool> acceptIncomingCall() async {
    if (_status != CallStatus.incomingRinging || _callId == null) return false;
    final myId = _socketService.currentUserId;
    if (myId == null) return false;

    try {
      await _ensureLocalMedia();
    } catch (e) {
      debugPrint('❌ Không thể mở Micro/Camera khi nghe máy: $e');
      _socketService.emitRejectCall(
        callId: _callId!,
        calleeId: myId,
        reason: 'Đối phương chưa cấp quyền Micro/Camera.',
      );
      await _cleanupAndReset(
        'Không thể truy cập Micro/Camera. Vui lòng cấp quyền rồi thử lại.',
      );
      return false;
    }

    _status = CallStatus.connecting;
    notifyListeners();

    _socketService.emitAcceptCall(callId: _callId!, calleeId: myId);
    return true;
  }

  /// Người nhận bấm Từ chối
  Future<void> rejectIncomingCall() async {
    final myId = _socketService.currentUserId;
    if (_callId != null && myId != null) {
      _socketService.emitRejectCall(callId: _callId!, calleeId: myId);
    }
    await _cleanupAndReset('Đã từ chối cuộc gọi.');
  }

  /// Hủy (khi đang đổ chuông) hoặc Kết thúc (khi đang gọi)
  Future<void> hangUp() async {
    final myId = _socketService.currentUserId;
    if (_callId != null && myId != null) {
      if (_status == CallStatus.outgoingRinging && _isCaller) {
        _socketService.emitCancelCall(callId: _callId!, callerId: myId);
      } else {
        _socketService.emitEndCall(callId: _callId!, userId: myId);
      }
    }
    await _cleanupAndReset('Cuộc gọi đã kết thúc.');
  }

  Future<void> _ensureLocalMedia() async {
    if (_localStream != null) return;

    final Map<String, dynamic> mediaConstraints = {
      'audio': true,
      'video': isVideoCall
          ? {
              'facingMode': 'user',
              'width': {'ideal': 640},
              'height': {'ideal': 480},
              'frameRate': {'ideal': 24},
            }
          : false,
    };

    _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
    localRenderer.srcObject = _localStream;

    if (!kIsWeb) {
      try {
        await Helper.setSpeakerphoneOn(_isSpeakerOn);
      } catch (e) {
        debugPrint('Không thể cài đặt loa ngoài mặc định: $e');
      }
    }
  }

  Future<void> _startWebRtcAsCaller() async {
    try {
      await _setupPeerConnectionAndMedia();
      final offer = await _peerConnection!.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': isVideoCall,
      });
      await _peerConnection!.setLocalDescription(offer);

      final myId = _socketService.currentUserId;
      if (myId != null && _peerId != null && _callId != null) {
        _socketService.emitWebRtcOffer(
          callId: _callId!,
          fromUserId: myId,
          targetUserId: _peerId!,
          sdp: {'sdp': offer.sdp, 'type': offer.type},
        );
      }
    } catch (e) {
      debugPrint('❌ Lỗi tạo WebRTC Offer: $e');
      await _handleRemoteTermination(
        'Không thể thiết lập kết nối. Vui lòng kiểm tra quyền Micro/Camera.',
      );
    }
  }

  Future<void> _handleReceivedOffer(Map<String, dynamic> sdpMap) async {
    try {
      await _setupPeerConnectionAndMedia();
      await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(sdpMap['sdp'], sdpMap['type']),
      );
      _remoteDescriptionSet = true;
      await _flushPendingCandidates();

      final answer = await _peerConnection!.createAnswer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': isVideoCall,
      });
      await _peerConnection!.setLocalDescription(answer);

      final myId = _socketService.currentUserId;
      if (myId != null && _peerId != null && _callId != null) {
        _socketService.emitWebRtcAnswer(
          callId: _callId!,
          fromUserId: myId,
          targetUserId: _peerId!,
          sdp: {'sdp': answer.sdp, 'type': answer.type},
        );
      }
    } catch (e) {
      debugPrint('❌ Lỗi xử lý WebRTC Offer: $e');
      await _handleRemoteTermination(
        'Không thể nhận cuộc gọi. Vui lòng kiểm tra quyền Micro/Camera.',
      );
    }
  }

  Future<void> _setupPeerConnectionAndMedia() async {
    _remoteDescriptionSet = false;
    _pendingRemoteCandidates.clear();

    await _ensureLocalMedia();

    _peerConnection = await createPeerConnection(_iceConfiguration);

    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      final myId = _socketService.currentUserId;
      if (myId != null &&
          _peerId != null &&
          _callId != null &&
          candidate.candidate != null) {
        _socketService.emitWebRtcIceCandidate(
          callId: _callId!,
          fromUserId: myId,
          targetUserId: _peerId!,
          candidate: {
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
          },
        );
      }
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams[0];
        if (event.track.kind == 'video' ||
            event.streams[0].getVideoTracks().isNotEmpty) {
          _hasRemoteVideo = true;
        }
        _markInCall();
        notifyListeners();
      }
    };

    _peerConnection!.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('📡 WebRTC ConnectionState: $state');
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _markInCall();
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _handleRemoteTermination('Mất kết nối giữa hai thiết bị.');
      }
    };
  }

  Future<void> _flushPendingCandidates() async {
    if (_peerConnection == null) return;
    for (final candidate in _pendingRemoteCandidates) {
      await _peerConnection!.addCandidate(candidate);
    }
    _pendingRemoteCandidates.clear();
  }

  void _markInCall() {
    if (_status == CallStatus.inCall) return;
    _status = CallStatus.inCall;
    _startDurationTimer();
    notifyListeners();
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _callDuration = Duration.zero;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _callDuration += const Duration(seconds: 1);
      notifyListeners();
    });
  }

  /// Bật / Tắt Micro
  void toggleMuteMic() {
    if (_localStream == null) return;
    _isMicMuted = !_isMicMuted;
    for (final track in _localStream!.getAudioTracks()) {
      track.enabled = !_isMicMuted;
    }
    notifyListeners();
  }

  /// Bật / Tắt Camera
  void toggleCamera() {
    if (_localStream == null || !isVideoCall) return;
    _isCameraOff = !_isCameraOff;
    for (final track in _localStream!.getVideoTracks()) {
      track.enabled = !_isCameraOff;
    }
    notifyListeners();
  }

  /// Đảo Camera trước / sau (trên điện thoại)
  Future<void> switchCamera() async {
    if (_localStream == null || !isVideoCall) return;
    final videoTracks = _localStream!.getVideoTracks();
    if (videoTracks.isEmpty) return;

    try {
      await Helper.switchCamera(videoTracks.first);
      _isFrontCamera = !_isFrontCamera;
      notifyListeners();
    } catch (e) {
      debugPrint('Thiết bị chỉ có 1 camera hoặc không hỗ trợ đảo camera: $e');
    }
  }

  /// Bật / Tắt Loa ngoài
  Future<void> toggleSpeaker() async {
    _isSpeakerOn = !_isSpeakerOn;
    if (!kIsWeb) {
      try {
        await Helper.setSpeakerphoneOn(_isSpeakerOn);
      } catch (e) {
        debugPrint('Không thể đổi loa ngoài: $e');
      }
    }
    notifyListeners();
  }

  Future<void> _handleRemoteTermination(String reason) async {
    if (_status == CallStatus.idle) return;
    final callback = onCloseCallUi;
    await _cleanupAndReset(reason);
    callback?.call(reason);
  }

  Future<void> _cleanupAndReset(String? reason) async {
    _durationTimer?.cancel();
    _durationTimer = null;

    try {
      _localStream?.getTracks().forEach((track) => track.stop());
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;

    try {
      await _peerConnection?.close();
      await _peerConnection?.dispose();
    } catch (_) {}
    _peerConnection = null;

    if (_renderersInitialized) {
      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    }

    _pendingRemoteCandidates.clear();
    _remoteDescriptionSet = false;

    _status = CallStatus.idle;
    _callId = null;
    _peerId = null;
    _conversationId = null;
    _isMicMuted = false;
    _isSpeakerOn = false;
    _isCameraOff = false;
    _isFrontCamera = true;
    _hasRemoteVideo = false;
    _endReason = reason;
    notifyListeners();
  }
}
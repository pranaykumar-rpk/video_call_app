import 'dart:async';
import 'dart:developer';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:video_call_app/models/call_state.dart';

class WebRTCService {
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  bool isMuted = false;
  bool isVideoOff = false;
  bool isSpeakerOn = true;
  bool isFrontCamera = true;

  // Callbacks
  void Function(MediaStream stream)? onRemoteStream;
  void Function(MediaStreamTrack track)? onRemoteTrackReceived;
  void Function(CallState state)? onConnectionStateChanged;

  Timer? _reconnectTimer;

  Future<void> init() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  Future<void> initLocalStream() async {
    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': {
        'facingMode': 'user',
      },
    });
    localRenderer.srcObject = _localStream;
  }

  Future<void> initPeerConnection() async {
    _peerConnection = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ],
    });

    // Add local tracks to peer connection
    for (var track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }

    // Handle remote tracks
    _peerConnection!.onTrack = (event) {
      log('Remote track received: ${event.track.kind}');
      if (event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
        onRemoteStream?.call(event.streams.first);
      }
      if (event.track.kind == 'video') {
        onRemoteTrackReceived?.call(event.track);
      }
    };

    // ICE connection state monitoring
    _peerConnection!.onIceConnectionState = (state) {
      log('ICE connection state: $state');
      switch (state) {
        case RTCIceConnectionState.RTCIceConnectionStateConnected:
        case RTCIceConnectionState.RTCIceConnectionStateCompleted:
          _reconnectTimer?.cancel();
          onConnectionStateChanged?.call(CallState.connected);
          break;
        case RTCIceConnectionState.RTCIceConnectionStateDisconnected:
          onConnectionStateChanged?.call(CallState.reconnecting);
          _attemptReconnect();
          break;
        case RTCIceConnectionState.RTCIceConnectionStateFailed:
          _reconnectTimer?.cancel();
          onConnectionStateChanged?.call(CallState.failed);
          break;
        case RTCIceConnectionState.RTCIceConnectionStateClosed:
          _reconnectTimer?.cancel();
          onConnectionStateChanged?.call(CallState.disconnected);
          break;
        default:
          break;
      }
    };
  }

  void _attemptReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () async {
      try {
        log('Attempting ICE restart...');
        final offer = await _peerConnection?.createOffer({
          'iceRestart': true,
        });
        if (offer != null) {
          await _peerConnection?.setLocalDescription(offer);
        }
      } catch (e) {
        log('ICE restart failed: $e');
        onConnectionStateChanged?.call(CallState.failed);
      }
    });
  }

  RTCPeerConnection? get peerConnection => _peerConnection;
  MediaStream? get localStream => _localStream;

  /// Creates an offer for the caller.
  Future<RTCSessionDescription> createOffer() async {
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    return offer;
  }

  /// Sets the remote offer and creates an answer (for callee).
  Future<RTCSessionDescription> createAnswer(
      Map<String, dynamic> offerData) async {
    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(offerData['sdp'], offerData['type']),
    );
    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);
    return answer;
  }

  /// Sets the remote answer (for caller).
  Future<void> setRemoteAnswer(RTCSessionDescription answer) async {
    await _peerConnection!.setRemoteDescription(answer);
  }

  /// Adds an ICE candidate from the remote peer.
  Future<void> addIceCandidate(RTCIceCandidate candidate) async {
    await _peerConnection?.addCandidate(candidate);
  }

  /// Sets callback for locally generated ICE candidates.
  void onIceCandidate(void Function(RTCIceCandidate candidate) callback) {
    _peerConnection?.onIceCandidate = (candidate) {
      if (candidate.candidate != null) {
        callback(candidate);
      }
    };
  }

  void toggleMute() {
    final audioTrack = _localStream?.getAudioTracks().firstOrNull;
    if (audioTrack != null) {
      audioTrack.enabled = !audioTrack.enabled;
      isMuted = !audioTrack.enabled;
    }
  }

  void toggleVideo() {
    final videoTrack = _localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      videoTrack.enabled = !videoTrack.enabled;
      isVideoOff = !videoTrack.enabled;
    }
  }

  Future<void> flipCamera() async {
    final videoTrack = _localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      await Helper.switchCamera(videoTrack);
      isFrontCamera = !isFrontCamera;
    }
  }

  Future<void> toggleSpeaker() async {
    isSpeakerOn = !isSpeakerOn;
    await Helper.setSpeakerphoneOn(isSpeakerOn);
  }

  Future<void> dispose() async {
    _reconnectTimer?.cancel();

    // Stop all local tracks
    _localStream?.getTracks().forEach((track) {
      track.stop();
    });
    _localStream?.dispose();

    await _peerConnection?.close();
    _peerConnection = null;

    await localRenderer.dispose();
    await remoteRenderer.dispose();
  }
}

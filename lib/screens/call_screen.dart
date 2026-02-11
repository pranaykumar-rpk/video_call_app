import 'dart:async';
import 'dart:developer';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:video_call_app/models/call_state.dart';
import 'package:video_call_app/services/nsfw_detection_service.dart';
import 'package:video_call_app/services/signaling_service.dart';
import 'package:video_call_app/services/webrtc_service.dart';
import 'package:video_call_app/theme/app_theme.dart';
import 'package:video_call_app/widgets/call_controls.dart';
import 'package:video_call_app/widgets/call_timer.dart';
import 'package:video_call_app/widgets/connection_status.dart';
import 'package:video_call_app/widgets/draggable_pip.dart';
import 'package:video_call_app/widgets/safe_video_view.dart';

class CallScreen extends StatefulWidget {
  final String roomId;
  final bool isCaller;

  const CallScreen({
    super.key,
    required this.roomId,
    required this.isCaller,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final WebRTCService _webrtc = WebRTCService();
  final SignalingService _signaling = SignalingService();
  final NsfwDetectionService _nsfw = NsfwDetectionService();
  final GlobalKey<CallTimerState> _timerKey = GlobalKey();

  CallState _callState = CallState.connecting;
  bool _isNsfwBlurred = false;
  bool _answerSet = false;

  @override
  void initState() {
    super.initState();
    _setupCallbacks();
    _startCall();
    WakelockPlus.enable();
  }

  void _setupCallbacks() {
    _webrtc.onConnectionStateChanged = (state) {
      setState(() => _callState = state);
      if (state == CallState.connected) {
        _timerKey.currentState?.start();
      } else if (state == CallState.disconnected ||
          state == CallState.failed) {
        _timerKey.currentState?.stop();
      }
    };

    _webrtc.onRemoteTrackReceived = (track) {
      _nsfw.startMonitoring(track);
    };

    _nsfw.onNsfwStateChanged = (isNsfw) {
      setState(() => _isNsfwBlurred = isNsfw);
    };
  }

  Future<void> _startCall() async {
    try {
      await _webrtc.init();
      await _webrtc.initLocalStream();
      await _webrtc.initPeerConnection();

      // Set up ICE candidate forwarding
      _webrtc.onIceCandidate((candidate) {
        _signaling.addIceCandidate(
            widget.roomId, candidate, widget.isCaller);
      });

      if (widget.isCaller) {
        await _callerFlow();
      } else {
        await _calleeFlow();
      }

      setState(() {});
    } catch (e) {
      log('Error starting call: $e');
      setState(() => _callState = CallState.failed);
    }
  }

  Future<void> _callerFlow() async {
    final offer = await _webrtc.createOffer();

    // Update the existing room doc with the offer
    await _signaling.sendOffer(widget.roomId, offer);

    // Listen for the callee's answer
    _signaling.listenForAnswer(widget.roomId, onAnswer: (answer) async {
      if (!_answerSet) {
        _answerSet = true;
        await _webrtc.setRemoteAnswer(answer);
      }
    });

    // Listen for remote ICE candidates
    _signaling.listenForRemoteCandidates(
      widget.roomId,
      isCaller: true,
      onCandidate: (candidate) => _webrtc.addIceCandidate(candidate),
    );
  }

  Future<void> _calleeFlow() async {
    final offerData = await _signaling.getRoomOffer(widget.roomId);
    if (offerData == null) {
      log('Room or offer not found');
      setState(() => _callState = CallState.failed);
      return;
    }

    final answer = await _webrtc.createAnswer(offerData);
    await _signaling.sendAnswer(widget.roomId, answer);

    // Listen for remote ICE candidates
    _signaling.listenForRemoteCandidates(
      widget.roomId,
      isCaller: false,
      onCandidate: (candidate) => _webrtc.addIceCandidate(candidate),
    );
  }

  Future<void> _endCall() async {
    _nsfw.dispose();
    _signaling.dispose();
    await _signaling.cleanupRoom(widget.roomId);
    await _webrtc.dispose();
    _timerKey.currentState?.stop();
    await WakelockPlus.disable();

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _onWillPop() async {
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Leave Call?'),
        content: const Text('Are you sure you want to end this call?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.error),
            child: const Text('Leave'),
          ),
        ],
      ),
    );

    if (shouldLeave == true) {
      await _endCall();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _nsfw.dispose();
    _signaling.dispose();
    _webrtc.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) {
          await _onWillPop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            // Remote video (full screen)
            Positioned.fill(
              child: SafeVideoView(
                renderer: _webrtc.remoteRenderer,
                isBlurred: _isNsfwBlurred,
              ),
            ),

            // Connecting overlay
            if (_callState == CallState.connecting)
              Positioned.fill(
                child: Container(
                  color: Colors.black54,
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: AppTheme.primary,
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Connecting...',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Top bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.glassFill,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.glassBorder),
                        ),
                        child: Row(
                          children: [
                            // Room ID chip
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                widget.roomId.substring(
                                    0,
                                    widget.roomId.length > 8
                                        ? 8
                                        : widget.roomId.length),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                            const Spacer(),
                            CallTimer(key: _timerKey),
                            const SizedBox(width: 12),
                            ConnectionStatus(state: _callState),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Local video PIP
            DraggablePip(
              renderer: _webrtc.localRenderer,
            ),

            // Bottom controls
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: CallControls(
                isMuted: _webrtc.isMuted,
                isVideoOff: _webrtc.isVideoOff,
                isSpeakerOn: _webrtc.isSpeakerOn,
                onToggleMute: () {
                  _webrtc.toggleMute();
                  setState(() {});
                },
                onToggleVideo: () {
                  _webrtc.toggleVideo();
                  setState(() {});
                },
                onFlipCamera: () => _webrtc.flipCamera(),
                onToggleSpeaker: () {
                  _webrtc.toggleSpeaker();
                  setState(() {});
                },
                onEndCall: _endCall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class CallScreen extends StatefulWidget {
  final String roomId;
  final bool isCaller;

  const CallScreen({super.key, required this.roomId, required this.isCaller});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final localRenderer = RTCVideoRenderer();
  final remoteRenderer = RTCVideoRenderer();
  MediaStream? localStream;
  RTCPeerConnection? peerConnection;

  bool isMuted = false;
  bool isVideoHidden = false;

  final FirebaseFirestore firestore = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    initRenderers();
    startCall();
  }

  Future<void> initRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  Future<void> startCall() async {
    await _initLocalStream();
    peerConnection = await _createPeerConnection();

    if (widget.isCaller) {
      await _createRoomLogic();
    } else {
      await _joinRoomLogic(widget.roomId);
    }
  }

  Future<void> _initLocalStream() async {
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': true,
    });
    localStream = stream;
    localRenderer.srcObject = stream;
  }

  Future<RTCPeerConnection> _createPeerConnection() async {
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
    });

    for (var track in localStream!.getTracks()) {
      pc.addTrack(track, localStream!);
    }

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) {
        setState(() {
          remoteRenderer.srcObject = event.streams.first;
        });
      }
    };

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        final candidateData = {
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        };
        final type = widget.isCaller ? 'callerCandidates' : 'calleeCandidates';
        firestore
            .collection('rooms')
            .doc(widget.roomId)
            .collection(type)
            .add(candidateData);
      }
    };

    return pc;
  }

  Future<void> _createRoomLogic() async {
    final roomRef = firestore.collection('rooms').doc(widget.roomId);
    final offer = await peerConnection!.createOffer();
    await peerConnection!.setLocalDescription(offer);
    await roomRef.set({'offer': offer.toMap()});

    roomRef.collection('calleeCandidates').snapshots().listen((snapshot) {
      for (var change in snapshot.docChanges) {
        final data = change.doc.data();
        if (data != null) {
          final candidate = RTCIceCandidate(
            data['candidate'],
            data['sdpMid'],
            data['sdpMLineIndex'],
          );
          peerConnection!.addCandidate(candidate);
        }
      }
    });

    roomRef.snapshots().listen((snapshot) async {
      final data = snapshot.data();
      if (data != null && data['answer'] != null) {
        final answer = RTCSessionDescription(
          data['answer']['sdp'],
          data['answer']['type'],
        );
        await peerConnection!.setRemoteDescription(answer);
      }
    });
  }

  Future<void> _joinRoomLogic(String roomId) async {
    final roomRef = firestore.collection('rooms').doc(roomId);
    final roomSnapshot = await roomRef.get();

    final data = roomSnapshot.data();
    if (data == null || data['offer'] == null) {
      log('Room or offer not found');
      return;
    }

    final offer = data['offer'];
    await peerConnection!.setRemoteDescription(
      RTCSessionDescription(offer['sdp'], offer['type']),
    );

    final answer = await peerConnection!.createAnswer();
    await peerConnection!.setLocalDescription(answer);
    await roomRef.update({'answer': answer.toMap()});

    roomRef.collection('callerCandidates').snapshots().listen((snapshot) {
      for (var change in snapshot.docChanges) {
        final data = change.doc.data();
        if (data != null) {
          final candidate = RTCIceCandidate(
            data['candidate'],
            data['sdpMid'],
            data['sdpMLineIndex'],
          );
          peerConnection!.addCandidate(candidate);
        }
      }
    });
  }

  void _toggleMute() {
    final audioTrack = localStream?.getAudioTracks().firstOrNull;
    if (audioTrack != null) {
      audioTrack.enabled = !audioTrack.enabled;
      setState(() => isMuted = !audioTrack.enabled);
    }
  }

  void _toggleVideo() {
    final videoTrack = localStream?.getVideoTracks().firstOrNull;
    if (videoTrack != null) {
      videoTrack.enabled = !videoTrack.enabled;
      setState(() => isVideoHidden = !videoTrack.enabled);
    }
  }

  void _endCall() {
    Navigator.pop(context);
  }

  @override
  void dispose() {
    localRenderer.dispose();
    remoteRenderer.dispose();
    peerConnection?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: RTCVideoView(remoteRenderer)),

          Positioned(
            bottom: 20,
            right: 20,
            width: 120,
            height: 160,
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: RTCVideoView(localRenderer, mirror: true),
            ),
          ),

          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 40),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildControlButton(
                    icon: isMuted ? Icons.mic_off : Icons.mic,
                    color: Colors.white,
                    onPressed: _toggleMute,
                  ),
                  const SizedBox(width: 30),
                  _buildControlButton(
                    icon: isVideoHidden ? Icons.videocam_off : Icons.videocam,
                    color: Colors.white,
                    onPressed: _toggleVideo,
                  ),
                  const SizedBox(width: 30),
                  _buildControlButton(
                    icon: Icons.call_end,
                    color: Colors.red,
                    onPressed: _endCall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required Color color, 
    required VoidCallback onPressed,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: CircleAvatar(
        radius: 28,
        backgroundColor: Colors.grey[800],
        child: Icon(icon, size: 30, color: color),
      ),
    );
  }
}

extension FirstOrNull<E> on List<E> {
  E? get firstOrNull => isNotEmpty ? first : null;
}

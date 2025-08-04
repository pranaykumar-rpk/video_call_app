import 'dart:developer';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:video_call_app/firebase_options.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:video_call_app/firebase_options.dart';
import 'package:video_call_app/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(title: 'Flutter WebRTC', home: HomeScreen());
  }
}

// Future<void> main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
//   runApp(const MyApp());
// }

// class MyApp extends StatelessWidget {
//   const MyApp({super.key});

//   @override
//   Widget build(BuildContext context) =>
//       const MaterialApp(home: VideoCallScreen());
// }

class VideoCallScreen extends StatefulWidget {
  const VideoCallScreen({super.key});

  @override
  State<VideoCallScreen> createState() => _VideoCallScreenState();
}

class _VideoCallScreenState extends State<VideoCallScreen> {
  final localRenderer = RTCVideoRenderer();
  final remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? peerConnection;
  MediaStream? localStream;

  final roomIdController = TextEditingController();
  final firestore = FirebaseFirestore.instance;
  String? roomId;

  @override
  void initState() {
    super.initState();
    initRenderers();
    _initLocalStream();
  }

  Future<void> initRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  Future<void> _initLocalStream() async {
    try {
      final stream = await navigator.mediaDevices.getUserMedia({
        'video': true,
        'audio': true,
      });
      localStream = stream;
      localRenderer.srcObject = stream;
    } catch (e) {
      log('Error getting user media: $e');
    }
  }

  Future<RTCPeerConnection> _createPeerConnection() async {
    final pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
    });

    localStream?.getTracks().forEach((track) {
      log('Adding local track: \${track.kind}');
      pc.addTrack(track, localStream!);
    });

    pc.onTrack = (event) {
      log('Remote track received: \${event.track.kind}');
      if (event.track.kind == 'video' && event.streams.isNotEmpty) {
        remoteRenderer.srcObject = event.streams.first;
      }
    };

    pc.onAddStream = (stream) {
      log('onAddStream fired');

      setState(() {
        remoteRenderer.srcObject = stream;
      });
    };

    pc.onIceConnectionState = (state) {
      log('ICE connection state: \$state');
    };

    return pc;
  }

  Future<void> _createRoom() async {
    peerConnection = await _createPeerConnection();

    final offer = await peerConnection!.createOffer();
    await peerConnection!.setLocalDescription(offer);

    final roomRef = firestore.collection('rooms').doc();
    roomId = roomRef.id;
    await roomRef.set({'offer': offer.toMap()});

    // Caller adds its ICE candidates
    peerConnection?.onIceCandidate = (candidate) {
      log('New ICE candidate (caller): \${candidate.candidate}');
      roomRef.collection('callerCandidates').add(candidate.toMap());
    };

    // ✅ Listen for callee's ICE candidates
    roomRef.collection('calleeCandidates').snapshots().listen((snapshot) {
      for (var doc in snapshot.docChanges) {
        final data = doc.doc.data();
        if (data != null) {
          final candidate = RTCIceCandidate(
            data['candidate'],
            data['sdpMid'],
            data['sdpMLineIndex'],
          );
          log('Caller received callee ICE: \${candidate.candidate}');
          peerConnection?.addCandidate(candidate);
        }
      }
    });

    // Listen for callee's answer
    roomRef.snapshots().listen((snapshot) async {
      final data = snapshot.data();
      if (data != null && data.containsKey('answer')) {
        final answer = RTCSessionDescription(
          data['answer']['sdp'],
          data['answer']['type'],
        );
        await peerConnection!.setRemoteDescription(answer);
        log("Answer set on caller.");
      }
    });

    setState(() {});
  }

  Future<void> _joinRoom(String roomId) async {
    log("Joining room: \$roomId");
    final roomRef = firestore.collection('rooms').doc(roomId);
    final roomSnapshot = await roomRef.get();
    final roomData = roomSnapshot.data();

    if (roomData == null) {
      log("Room not found.");
      return;
    }

    peerConnection = await _createPeerConnection();

    // Callee sends its ICE candidates
    peerConnection?.onIceCandidate = (candidate) {
      log('New ICE candidate (callee): \${candidate.candidate}');
      roomRef.collection('calleeCandidates').add(candidate.toMap());
    };

    // Callee listens for caller's ICE
    roomRef.collection('callerCandidates').snapshots().listen((snapshot) {
      for (var doc in snapshot.docChanges) {
        final data = doc.doc.data();
        if (data != null) {
          final candidate = RTCIceCandidate(
            data['candidate'],
            data['sdpMid'],
            data['sdpMLineIndex'],
          );
          log('Callee received caller ICE: \${candidate.candidate}');
          peerConnection?.addCandidate(candidate);
        }
      }
    });

    // Set caller's offer
    final offer = roomData['offer'];
    await peerConnection!.setRemoteDescription(
      RTCSessionDescription(offer['sdp'], offer['type']),
    );

    // Send callee's answer
    final answer = await peerConnection!.createAnswer();
    await peerConnection!.setLocalDescription(answer);
    await roomRef.update({'answer': answer.toMap()});
    log("Answer sent to room.");
  }

  @override
  void dispose() {
    localRenderer.dispose();
    remoteRenderer.dispose();
    peerConnection?.close();
    roomIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Flutter WebRTC Call")),
      body: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          children: [
            const Text("Local Video"),
            Expanded(child: RTCVideoView(localRenderer, mirror: true)),
            const Text("Remote Video"),
            Expanded(child: RTCVideoView(remoteRenderer)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: roomIdController,
                    decoration: const InputDecoration(labelText: 'Room ID'),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _joinRoom(roomIdController.text.trim()),
                  child: const Text("Join Room"),
                ),
              ],
            ),
            ElevatedButton(
              onPressed: _createRoom,
              child: const Text("Create Room"),
            ),
            if (roomId != null) SelectableText("Share this Room ID:$roomId"),
          ],
        ),
      ),
    );
  }
}

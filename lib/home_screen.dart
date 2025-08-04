import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'call_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController roomIdController = TextEditingController();
  final FirebaseFirestore firestore = FirebaseFirestore.instance;
  String? createdRoomId;

  Future<void> _createRoom() async {
    final roomRef = firestore.collection('rooms').doc();
    await roomRef.set({});
    setState(() {
      createdRoomId = roomRef.id;
    });

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(roomId: roomRef.id, isCaller: true),
      ),
    );
  }

  void _joinRoom() {
    final roomId = roomIdController.text.trim();
    if (roomId.isNotEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CallScreen(roomId: roomId, isCaller: false),
        ),
      );
    }
  }

  @override
  void dispose() {
    roomIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('WebRTC Home')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ElevatedButton(
              onPressed: _createRoom,
              child: const Text('Create Room'),
            ),
            if (createdRoomId != null)
              SelectableText('Room created: $createdRoomId'),
            const SizedBox(height: 20),
            TextField(
              controller: roomIdController,
              decoration: const InputDecoration(
                labelText: 'Enter Room ID to Join',
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: _joinRoom,
              child: const Text('Join Room'),
            ),
          ],
        ),
      ),
    );
  }
}

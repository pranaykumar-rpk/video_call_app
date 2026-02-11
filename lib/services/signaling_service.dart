import 'dart:async';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class SignalingService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final List<StreamSubscription> _subscriptions = [];

  /// Creates a new room and stores the offer.
  /// Returns the room ID.
  Future<String> createRoom(RTCSessionDescription offer) async {
    final roomRef = _firestore.collection('rooms').doc();
    await roomRef.set({'offer': offer.toMap()});
    return roomRef.id;
  }

  /// Updates an existing room doc with the offer (room was pre-created by home screen).
  Future<void> sendOffer(
      String roomId, RTCSessionDescription offer) async {
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .set({'offer': offer.toMap()});
  }

  /// Fetches the offer from an existing room.
  /// Returns null if the room doesn't exist.
  Future<Map<String, dynamic>?> getRoomOffer(String roomId) async {
    final snapshot =
        await _firestore.collection('rooms').doc(roomId).get();
    final data = snapshot.data();
    if (data == null || data['offer'] == null) return null;
    return data['offer'] as Map<String, dynamic>;
  }

  /// Sends the answer to the room.
  Future<void> sendAnswer(
      String roomId, RTCSessionDescription answer) async {
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .update({'answer': answer.toMap()});
  }

  /// Adds an ICE candidate to the appropriate subcollection.
  Future<void> addIceCandidate(
      String roomId, RTCIceCandidate candidate, bool isCaller) async {
    final type = isCaller ? 'callerCandidates' : 'calleeCandidates';
    await _firestore
        .collection('rooms')
        .doc(roomId)
        .collection(type)
        .add({
      'candidate': candidate.candidate,
      'sdpMid': candidate.sdpMid,
      'sdpMLineIndex': candidate.sdpMLineIndex,
    });
  }

  /// Listens for remote ICE candidates.
  void listenForRemoteCandidates(
    String roomId, {
    required bool isCaller,
    required void Function(RTCIceCandidate candidate) onCandidate,
  }) {
    final type = isCaller ? 'calleeCandidates' : 'callerCandidates';
    final sub = _firestore
        .collection('rooms')
        .doc(roomId)
        .collection(type)
        .snapshots()
        .listen((snapshot) {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data != null) {
            onCandidate(RTCIceCandidate(
              data['candidate'],
              data['sdpMid'],
              data['sdpMLineIndex'],
            ));
          }
        }
      }
    });
    _subscriptions.add(sub);
  }

  /// Listens for the answer on a room (used by the caller).
  void listenForAnswer(
    String roomId, {
    required void Function(RTCSessionDescription answer) onAnswer,
  }) {
    final sub = _firestore
        .collection('rooms')
        .doc(roomId)
        .snapshots()
        .listen((snapshot) {
      final data = snapshot.data();
      if (data != null && data['answer'] != null) {
        onAnswer(RTCSessionDescription(
          data['answer']['sdp'],
          data['answer']['type'],
        ));
      }
    });
    _subscriptions.add(sub);
  }

  /// Deletes a room and all its subcollections.
  Future<void> cleanupRoom(String roomId) async {
    try {
      final roomRef = _firestore.collection('rooms').doc(roomId);

      // Delete subcollection docs first
      for (final sub in ['callerCandidates', 'calleeCandidates']) {
        final docs = await roomRef.collection(sub).get();
        for (final doc in docs.docs) {
          await doc.reference.delete();
        }
      }

      // Delete the room document
      await roomRef.delete();
    } catch (e) {
      log('Error cleaning up room: $e');
    }
  }

  /// Cancels all subscriptions.
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
  }
}

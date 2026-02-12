# SafeCall — Full Project Reference

## File Structure

```
lib/
├── main.dart                         # Firebase init → SafeCallApp
├── app.dart                          # MaterialApp + Material 3 dark theme + routes
├── firebase_options.dart             # Auto-generated (Firebase project: ticketing-system-cebc2)
├── theme/
│   └── app_theme.dart                # Colors, glassmorphism tokens, Inter font
├── models/
│   └── call_state.dart               # enum: idle, connecting, connected, reconnecting, disconnected, failed
├── services/
│   ├── webrtc_service.dart           # Peer connection, media controls, ICE reconnection
│   ├── signaling_service.dart        # Firestore signaling (rooms collection)
│   ├── nsfw_detection_service.dart   # On-device NSFW frame analysis
│   └── permission_service.dart       # Camera/mic permission handling
├── screens/
│   ├── splash_screen.dart            # 2s animated splash → home
│   ├── home_screen.dart              # Create/join room with glassmorphic UI
│   └── call_screen.dart              # Call orchestrator — wires all 3 services
└── widgets/
    ├── glass_card.dart               # BackdropFilter + semi-transparent container
    ├── safe_video_view.dart          # RTCVideoView + opaque NSFW block overlay
    ├── call_controls.dart            # 5-button glassmorphic bottom bar
    ├── call_timer.dart               # MM:SS / HH:MM:SS elapsed timer
    ├── connection_status.dart        # Colored dot + label, pulsing animation
    └── draggable_pip.dart            # Draggable local video picture-in-picture
```

---

## Dependencies

| Package | Version | Purpose |
|---|---|---|
| flutter_webrtc | git:main | WebRTC peer connections, video rendering |
| cloud_firestore | ^4.12.1 | Signaling relay (rooms, ICE candidates) |
| firebase_core | ^2.31.0 | Firebase initialization |
| permission_handler | ^11.3.0 | Camera/mic runtime permissions |
| nsfw_detector_flutter | ^1.0.5 | On-device NSFW detection (Yahoo open_nsfw) |
| share_plus | ^7.2.2 | Native share sheet for room IDs |
| wakelock_plus | ^1.2.0 | Keep screen on during calls |
| flutter_animate | ^4.5.0 | UI entrance animations |
| google_fonts | ^6.1.0 | Inter font for typography |

---

## Theme Constants

| Token | Value | Usage |
|---|---|---|
| background | `#0D0D1A` | Scaffold background |
| surface | `#1A1A2E` | Card backgrounds, dialogs |
| primary | `#00D4FF` (cyan) | Buttons, accents, focus borders |
| success | `#00E676` (green) | Join button, connected status |
| error | `#FF1744` (red) | End call, muted icons, NSFW shield |
| warning | `#FFAB00` (amber) | Connecting/reconnecting status |
| glassFill | `rgba(255,255,255,0.08)` | Glass container fill |
| glassBorder | `rgba(255,255,255,0.15)` | Glass container border |

---

## Architecture — Service Layer

### WebRTCService (`services/webrtc_service.dart`)

**Owns:** `RTCPeerConnection`, `MediaStream`, `RTCVideoRenderer` (local + remote)

**State fields:** `isMuted`, `isVideoOff`, `isSpeakerOn`, `isFrontCamera`

**Callbacks:**
- `onRemoteStream(MediaStream)` — when remote stream arrives
- `onRemoteTrackReceived(MediaStreamTrack)` — when remote video track arrives (triggers NSFW monitoring)
- `onConnectionStateChanged(CallState)` — ICE state mapped to CallState

**Lifecycle:**
```
init() → initLocalStream() → initPeerConnection() → createOffer()/createAnswer()
  ...call active...
dispose() → stops tracks, closes peer connection, disposes renderers
```

**Media controls:**
- `toggleMute()` → `audioTrack.enabled = !enabled`
- `toggleVideo()` → `videoTrack.enabled = !enabled`
- `flipCamera()` → `Helper.switchCamera(videoTrack)`
- `toggleSpeaker()` → `Helper.setSpeakerphoneOn(bool)`

**Reconnection:** On ICE `disconnected` → waits 5s → attempts ICE restart (`createOffer({iceRestart: true})`). On ICE `failed` → reports to UI.

---

### SignalingService (`services/signaling_service.dart`)

**Owns:** Firestore references, list of `StreamSubscription`

**Firestore structure:**
```
rooms/{roomId}
  ├── offer: {sdp, type}
  ├── answer: {sdp, type}
  ├── callerCandidates/{id}: {candidate, sdpMid, sdpMLineIndex}
  └── calleeCandidates/{id}: {candidate, sdpMid, sdpMLineIndex}
```

**Methods:**
| Method | Used by | Description |
|---|---|---|
| `createRoom(offer)` | — | Creates new room doc with offer (returns ID) |
| `sendOffer(roomId, offer)` | Caller | Updates existing room doc with offer |
| `getRoomOffer(roomId)` | Callee | Reads offer from room doc |
| `sendAnswer(roomId, answer)` | Callee | Writes answer to room doc |
| `addIceCandidate(roomId, candidate, isCaller)` | Both | Adds to callerCandidates or calleeCandidates |
| `listenForRemoteCandidates(roomId, isCaller, onCandidate)` | Both | Listens for remote ICE candidates |
| `listenForAnswer(roomId, onAnswer)` | Caller | Listens for callee's answer |
| `cleanupRoom(roomId)` | End call | Deletes subcollection docs then room doc |
| `dispose()` | End call | Cancels all StreamSubscriptions |

---

### NsfwDetectionService (`services/nsfw_detection_service.dart`)

**Config:**
- Threshold: `0.70`
- Analysis interval: `2 seconds`
- Hysteresis: `3 consecutive clean frames` (6s) before unblurring

**Flow:**
```
startMonitoring(remoteVideoTrack)
  → Timer.periodic(2s)
    → captureFrame() → ByteBuffer → asUint8List()
    → NsfwDetector.detectNSFWFromBytes(bytes)
    → NsfwResult? { score: double, isNsfw: bool }
    → score > 0.70 → block immediately
    → 3 consecutive clean → unblock
```

**Guard:** `_isAnalyzing` flag prevents overlapping inference calls.

**Package API (`nsfw_detector_flutter` v1.0.5):**
```dart
final detector = await NsfwDetector.load();            // loads Yahoo open_nsfw model
final NsfwResult? result = await detector.detectNSFWFromBytes(Uint8List bytes);
result?.score   // double 0.0-1.0
result?.isNsfw  // bool (uses default 0.7 threshold)
```

---

## Architecture — Call Screen Orchestration

`CallScreen` receives `roomId` + `isCaller`, creates all 3 services, wires callbacks:

```
┌──────────────────────────────────────────────────────┐
│ CallScreen (StatefulWidget)                          │
│                                                      │
│  WebRTCService ──→ onRemoteTrackReceived ──→ NsfwDetectionService
│       │                                         │
│       │            onConnectionStateChanged     onNsfwStateChanged
│       │                    ↓                        ↓
│       │              setState(callState)      setState(isBlurred)
│       │                                              │
│  onIceCandidate ──→ SignalingService                 │
│                     listenForAnswer                  │
│                     listenForRemoteCandidates         │
│                                                      │
│  UI: SafeVideoView(remote) + DraggablePip(local)    │
│       + top bar (room ID, timer, status)             │
│       + CallControls (bottom)                        │
└──────────────────────────────────────────────────────┘
```

**Caller flow:** `initPeerConnection → createOffer → sendOffer → listenForAnswer → listenForRemoteCandidates`

**Callee flow:** `initPeerConnection → getRoomOffer → createAnswer → sendAnswer → listenForRemoteCandidates`

**End call cleanup order:**
1. `_nsfw.dispose()` — stop monitoring
2. `_signaling.dispose()` — cancel subscriptions
3. `_signaling.cleanupRoom(roomId)` — delete Firestore data
4. `_webrtc.dispose()` — close peer connection, stop tracks
5. `WakelockPlus.disable()`
6. `Navigator.pop()`

---

## Platform Configuration

| File | Change | Reason |
|---|---|---|
| `android/app/build.gradle.kts` | `minSdk = 26` | Required by nsfw_detector_flutter |
| `ios/Podfile` | `platform :ios, '13.0'` | Required by dependencies |
| `firestore.rules` | Scoped to `rooms/{roomId}` + subcollections only | Security — deny everything else |

---

## flutter_webrtc Key APIs

| API | Description |
|---|---|
| `navigator.mediaDevices.getUserMedia(constraints)` | Get camera/mic stream |
| `createPeerConnection(config)` | Top-level function — creates RTCPeerConnection |
| `pc.createOffer()` / `pc.createAnswer()` | SDP negotiation |
| `pc.setLocalDescription(sdp)` / `pc.setRemoteDescription(sdp)` | Set SDP |
| `pc.addCandidate(candidate)` | Add ICE candidate |
| `pc.onTrack` | Callback for remote tracks |
| `pc.onIceCandidate` | Callback for local ICE candidates |
| `pc.onIceConnectionState` | ICE state monitoring |
| `Helper.switchCamera(track)` | Flip front/back camera |
| `Helper.setSpeakerphoneOn(bool)` | Route audio to speaker/earpiece |
| `track.captureFrame()` | Returns `Future<ByteBuffer>` (PNG bytes) |

---

## UI Widget Quick Reference

| Widget | Key Props | Notes |
|---|---|---|
| `GlassCard` | `child`, `padding`, `borderRadius` | BackdropFilter blur:10, glassFill + glassBorder |
| `SafeVideoView` | `renderer`, `mirror`, `isBlurred` | When blurred: opaque black + red shield icon |
| `CallControls` | `isMuted`, `isVideoOff`, `isSpeakerOn`, 5 callbacks | Glassmorphic pill bar, animated press scale |
| `CallTimer` | key: `GlobalKey<CallTimerState>` | Call `.start()` / `.stop()` via key |
| `ConnectionStatus` | `state: CallState` | Pulsing dot for connecting/reconnecting |
| `DraggablePip` | `renderer`, `isBlurred` | 120x160, draggable, screen-constrained |

---

## Common Issues & Solutions

| Issue | Solution |
|---|---|
| Method name `createPeerConnection` conflicts with flutter_webrtc top-level function | Renamed to `initPeerConnection` |
| `share_plus` v7 API confusion | Use `Share.share('text')` — not SharePlus/ShareParams |
| NSFW result property name | `.score` not `.nsfwScore` |
| `captureFrame()` nullability | Returns non-nullable `ByteBuffer`; result from `detectNSFWFromBytes` IS nullable |
| Firestore subcollection cleanup | Must delete all docs in subcollections manually before deleting parent doc |

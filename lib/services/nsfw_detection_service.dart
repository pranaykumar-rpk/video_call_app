import 'dart:async';
import 'dart:developer';
import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:nsfw_detector_flutter/nsfw_detector_flutter.dart';

class NsfwDetectionService {
  static const double _nsfwThreshold = 0.70;
  static const int _cleanFramesRequired = 3; // 3 consecutive clean = 6 seconds
  static const Duration _analysisInterval = Duration(seconds: 2);

  Timer? _timer;
  bool _isAnalyzing = false;
  int _consecutiveCleanFrames = 0;

  bool isNsfwDetected = false;
  void Function(bool isNsfw)? onNsfwStateChanged;

  NsfwDetector? _detector;

  Future<void> _ensureDetector() async {
    _detector ??= await NsfwDetector.load();
  }

  /// Starts periodic NSFW monitoring on the given remote video track.
  Future<void> startMonitoring(MediaStreamTrack remoteVideoTrack) async {
    await _ensureDetector();
    _timer?.cancel();
    _timer = Timer.periodic(_analysisInterval, (_) {
      _analyzeFrame(remoteVideoTrack);
    });
  }

  Future<void> _analyzeFrame(MediaStreamTrack track) async {
    if (_isAnalyzing) return;
    _isAnalyzing = true;

    try {
      final frame = await track.captureFrame();
      final Uint8List bytes = frame.asUint8List();
      final result = await _detector!.detectNSFWFromBytes(bytes);

      if (result == null) {
        _isAnalyzing = false;
        return;
      }

      final nsfwScore = result.score;
      log('NSFW score: $nsfwScore');

      if (nsfwScore > _nsfwThreshold) {
        _consecutiveCleanFrames = 0;
        if (!isNsfwDetected) {
          isNsfwDetected = true;
          onNsfwStateChanged?.call(true);
        }
      } else {
        _consecutiveCleanFrames++;
        if (isNsfwDetected &&
            _consecutiveCleanFrames >= _cleanFramesRequired) {
          isNsfwDetected = false;
          onNsfwStateChanged?.call(false);
        }
      }
    } catch (e) {
      log('NSFW analysis error: $e');
    } finally {
      _isAnalyzing = false;
    }
  }

  void stopMonitoring() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    stopMonitoring();
    _detector = null;
    isNsfwDetected = false;
    _consecutiveCleanFrames = 0;
  }
}

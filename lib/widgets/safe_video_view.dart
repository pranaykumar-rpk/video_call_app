import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:video_call_app/theme/app_theme.dart';

class SafeVideoView extends StatelessWidget {
  final RTCVideoRenderer renderer;
  final bool mirror;
  final bool isBlurred;

  const SafeVideoView({
    super.key,
    required this.renderer,
    this.mirror = false,
    this.isBlurred = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RTCVideoView(
          renderer,
          mirror: mirror,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        ),
        if (isBlurred)
          Container(
            color: Colors.black,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.shield_outlined,
                    size: 56,
                    color: AppTheme.error,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Content blocked\nfor safety',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

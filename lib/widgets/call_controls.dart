import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:video_call_app/theme/app_theme.dart';

class CallControls extends StatelessWidget {
  final bool isMuted;
  final bool isVideoOff;
  final bool isSpeakerOn;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleVideo;
  final VoidCallback onFlipCamera;
  final VoidCallback onToggleSpeaker;
  final VoidCallback onEndCall;

  const CallControls({
    super.key,
    required this.isMuted,
    required this.isVideoOff,
    required this.isSpeakerOn,
    required this.onToggleMute,
    required this.onToggleVideo,
    required this.onFlipCamera,
    required this.onToggleSpeaker,
    required this.onEndCall,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 24, left: 20, right: 20),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(40),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.glassFill,
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ControlButton(
                    icon: isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    isActive: !isMuted,
                    activeColor: Colors.white,
                    inactiveColor: AppTheme.error,
                    onPressed: onToggleMute,
                  ),
                  _ControlButton(
                    icon: isVideoOff
                        ? Icons.videocam_off_rounded
                        : Icons.videocam_rounded,
                    isActive: !isVideoOff,
                    activeColor: Colors.white,
                    inactiveColor: AppTheme.error,
                    onPressed: onToggleVideo,
                  ),
                  _ControlButton(
                    icon: Icons.cameraswitch_rounded,
                    isActive: true,
                    activeColor: Colors.white,
                    onPressed: onFlipCamera,
                  ),
                  _ControlButton(
                    icon: isSpeakerOn
                        ? Icons.volume_up_rounded
                        : Icons.hearing_rounded,
                    isActive: isSpeakerOn,
                    activeColor: Colors.white,
                    inactiveColor: Colors.white54,
                    onPressed: onToggleSpeaker,
                  ),
                  _EndCallButton(onPressed: onEndCall),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ControlButton extends StatefulWidget {
  final IconData icon;
  final bool isActive;
  final Color activeColor;
  final Color? inactiveColor;
  final VoidCallback onPressed;

  const _ControlButton({
    required this.icon,
    required this.isActive,
    required this.activeColor,
    this.inactiveColor,
    required this.onPressed,
  });

  @override
  State<_ControlButton> createState() => _ControlButtonState();
}

class _ControlButtonState extends State<_ControlButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.isActive
        ? widget.activeColor
        : (widget.inactiveColor ?? widget.activeColor);

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.85 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.isActive
                ? Colors.white.withValues(alpha: 0.12)
                : AppTheme.error.withValues(alpha: 0.2),
          ),
          child: Icon(widget.icon, color: color, size: 24),
        ),
      ),
    );
  }
}

class _EndCallButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _EndCallButton({required this.onPressed});

  @override
  State<_EndCallButton> createState() => _EndCallButtonState();
}

class _EndCallButtonState extends State<_EndCallButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed ? 0.85 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: 56,
          height: 56,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.error,
          ),
          child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}

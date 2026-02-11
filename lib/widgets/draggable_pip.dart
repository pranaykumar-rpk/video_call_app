import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:video_call_app/theme/app_theme.dart';
import 'package:video_call_app/widgets/safe_video_view.dart';

class DraggablePip extends StatefulWidget {
  final RTCVideoRenderer renderer;
  final bool isBlurred;

  const DraggablePip({
    super.key,
    required this.renderer,
    this.isBlurred = false,
  });

  @override
  State<DraggablePip> createState() => _DraggablePipState();
}

class _DraggablePipState extends State<DraggablePip> {
  Offset _position = const Offset(20, 60);
  static const double _width = 120;
  static const double _height = 160;

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;

    return Positioned(
      left: _position.dx,
      top: _position.dy,
      width: _width,
      height: _height,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            double newX = _position.dx + details.delta.dx;
            double newY = _position.dy + details.delta.dy;

            // Constrain within screen bounds
            newX = newX.clamp(0, screenSize.width - _width);
            newY = newY.clamp(0, screenSize.height - _height);

            _position = Offset(newX, newY);
          });
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.glassBorder, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SafeVideoView(
              renderer: widget.renderer,
              mirror: true,
              isBlurred: widget.isBlurred,
            ),
          ),
        ),
      ),
    );
  }
}

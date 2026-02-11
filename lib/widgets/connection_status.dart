import 'package:flutter/material.dart';
import 'package:video_call_app/models/call_state.dart';
import 'package:video_call_app/theme/app_theme.dart';

class ConnectionStatus extends StatefulWidget {
  final CallState state;

  const ConnectionStatus({super.key, required this.state});

  @override
  State<ConnectionStatus> createState() => _ConnectionStatusState();
}

class _ConnectionStatusState extends State<ConnectionStatus>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _updateAnimation();
  }

  @override
  void didUpdateWidget(ConnectionStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    if (widget.state == CallState.connecting ||
        widget.state == CallState.reconnecting) {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.stop();
      _pulseController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (widget.state) {
      CallState.idle => (Colors.white54, 'Idle'),
      CallState.connecting => (AppTheme.warning, 'Connecting...'),
      CallState.connected => (AppTheme.success, 'Connected'),
      CallState.reconnecting => (AppTheme.warning, 'Reconnecting...'),
      CallState.disconnected => (AppTheme.error, 'Disconnected'),
      CallState.failed => (AppTheme.error, 'Failed'),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: _pulseController,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

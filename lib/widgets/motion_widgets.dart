import 'package:flutter/material.dart';

/// Tactile press-bounce widget (Flutter equivalent of framer-motion's `whileTap`).
/// Uses hardware-accelerated transform scale only for smooth 60fps feedback.
class TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  const TapScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
  });

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _isPressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _isPressed = false),
      onTapCancel: widget.onTap == null ? null : () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Smooth GPU-accelerated opacity + slide-in reveal (equivalent of `whileInView`).
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int delayMs;
  final double offsetY;
  final Duration duration;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.offsetY = 16,
    this.duration = const Duration(milliseconds: 360),
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: duration.inMilliseconds + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final delayed = delayMs > 0
            ? ((value * (duration.inMilliseconds + delayMs) - delayMs) / duration.inMilliseconds)
                .clamp(0.0, 1.0)
            : value;
        return Opacity(
          opacity: delayed,
          child: Transform.translate(
            offset: Offset(0, (1.0 - delayed) * offsetY),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

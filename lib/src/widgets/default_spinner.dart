import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The loading indicator [AsyncShardBuilder] shows without an `onLoading`.
///
/// Drawn here rather than taken from Material, so that shard works in any kind
/// of app. Internal to the package: not exported.
class DefaultSpinner extends StatefulWidget {
  const DefaultSpinner({super.key});

  @override
  State<DefaultSpinner> createState() => _DefaultSpinnerState();
}

class _DefaultSpinnerState extends State<DefaultSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: const CustomPaint(size: Size.square(36), painter: _ArcPainter()),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter();

  static const _strokeWidth = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawArc(
      (Offset.zero & size).deflate(_strokeWidth / 2),
      -math.pi / 2,
      math.pi * 1.5,
      false,
      Paint()
        // Mid-grey, visible on light and dark backgrounds.
        ..color = const Color(0xFF808080)
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => false;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../ui/listening_circle.dart';

/// The full circle that means the room is being heard.
///
/// It breathes so that a frozen app looks different from a quiet night. Eight
/// small steps a second are enough for that, and spare a phone that does this
/// until morning the heat of drawing at full speed.
class BreathingDot extends StatefulWidget {
  const BreathingDot({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<BreathingDot> createState() => _BreathingDotState();
}

class _BreathingDotState extends State<BreathingDot> {
  static const _step = Duration(milliseconds: 125);
  static const _stepsPerBreath = 40;

  Timer? _timer;
  int _at = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    _timer = MediaQuery.disableAnimationsOf(context)
        ? null
        : Timer.periodic(_step, (_) => setState(() => _at++));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final breath =
        (1 - math.cos(_at % _stepsPerBreath / _stepsPerBreath * 2 * math.pi)) /
        2;
    return RepaintBoundary(
      child: Transform.scale(
        scale: 1 + .07 * breath,
        child: ListeningCircle(size: widget.size, color: widget.color),
      ),
    );
  }
}

/// The broken ring that means nobody knows yet, with few enough pieces to
/// still look broken at the size of a small dot.
class BrokenRing extends StatelessWidget {
  const BrokenRing({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BrokenRingPainter(color));
}

class _BrokenRingPainter extends CustomPainter {
  const _BrokenRingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const pieces = 6;
    final width = size.width * .11;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final arc = (Offset.zero & size).deflate(width / 2);
    for (var i = 0; i < pieces; i++) {
      canvas.drawArc(
        arc,
        i * 2 * math.pi / pieces,
        2 * math.pi / pieces * .62,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BrokenRingPainter old) => old.color != color;
}

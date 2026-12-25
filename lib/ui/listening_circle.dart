import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The largest a state circle can be and still leave room for the controls.
double circleSize(BuildContext context, double designed) =>
    math.min(designed, MediaQuery.sizeOf(context).height * designed / 844);

/// The full circle that means the nursery is being heard.
///
/// Never show it, at any size, while contact is uncertain.
class ListeningCircle extends StatelessWidget {
  const ListeningCircle({
    super.key,
    required this.size,
    this.level,
    this.color = AppColors.listening,
    this.child,
  });

  final double size;

  /// How loud the room is, from 0 to 1. Moves the rings around the circle, so
  /// pass only what was really measured. Null draws one still ring.
  final double? level;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final level = this.level?.clamp(0.0, 1.0);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          if (level == null)
            _ring(context, 1.13, .28)
          else ...[
            _ring(context, 1.06 + level * .2, .16),
            _ring(context, 1.03 + level * .1, .28),
          ],
          DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          if (child case final child?)
            Padding(
              padding: EdgeInsets.all(size * .09),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: AppColors.dayInk),
                  textAlign: TextAlign.center,
                  child: child,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ring(BuildContext context, double scale, double opacity) =>
      AnimatedScale(
        scale: scale,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: opacity),
          ),
        ),
      );
}

/// The broken yellow ring that means contact is uncertain.
class CheckingRing extends StatelessWidget {
  const CheckingRing({super.key, required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _BrokenRing(small: size < 100),
    child: SizedBox.square(
      dimension: size,
      child: Padding(
        padding: EdgeInsets.all(size * .11),
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    ),
  );
}

class _BrokenRing extends CustomPainter {
  const _BrokenRing({required this.small});

  /// Fewer, thicker pieces, so that it still reads as broken.
  final bool small;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.lostContact
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * (small ? .09 : .035);
    final dashes = small ? 6 : 14;
    final step = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        (Offset.zero & size).deflate(paint.strokeWidth / 2 + 1),
        i * step,
        step * .56,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BrokenRing oldDelegate) => small != oldDelegate.small;
}

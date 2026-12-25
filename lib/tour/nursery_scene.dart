import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';

enum TourBaby { asleep, awake, crying }

/// What the screen of the drawn nursery phone shows.
enum TourNurseryPhone { code, listening, lamp, off }

/// Where things are in the drawing, on its 350 by 200 grid.
abstract final class SceneSpots {
  static const size = Size(350, 200);
  static const cot = Rect.fromLTRB(16, 60, 216, 184);
  static const phone = Rect.fromLTRB(254, 34, 350, 184);
  static const code = Rect.fromLTWH(279, 66, 46, 46);

  /// The grid scaled to fit [box], standing on its floor.
  static Rect place(Rect spot, Size box) {
    final scale = scaleFor(box);
    final left = (box.width - size.width * scale) / 2;
    final top = box.height - size.height * scale;
    return Rect.fromLTWH(
      left + spot.left * scale,
      top + spot.top * scale,
      spot.width * scale,
      spot.height * scale,
    );
  }

  static double scaleFor(Size box) =>
      math.min(box.width / size.width, box.height / size.height);
}

Paint _fill(Color color) => Paint()..color = color;

Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

const _skin = Color(0xFFFCE3DB);
const _skinShade = Color(0xFFF3C4B9);
const _hair = Color(0xFF7E443F);
const _features = Color(0xFF5A2B2B);
const _sleepingBag = Color(0xFFF6D0C6);
const _dots = Color(0xFFD08F84);
const _wood = Color(0xFFD9958A);

/// The room from the side: a baby in a cot, and a phone on a stand.
class NurseryScenePainter extends CustomPainter {
  const NurseryScenePainter({
    required this.baby,
    required this.phone,
    required this.shade,
    this.tilt = 0,
    this.waves = 0,
  });

  final TourBaby baby;
  final TourNurseryPhone phone;

  /// The light in the room. White leaves the drawing as it is, black hides it.
  final Color shade;

  /// How far the cot rocks, in radians.
  final double tilt;

  /// How many waves of sound reach the phone, up to 3.
  final int waves;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = SceneSpots.scaleFor(size);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(
        (size.width - SceneSpots.size.width * scale) / 2,
        size.height - SceneSpots.size.height * scale,
      )
      ..scale(scale);
    // Wider and higher than the grid, for boxes of another shape.
    const room = Rect.fromLTRB(-700, -700, 1050, 210);
    canvas
      ..drawRect(room, _fill(const Color(0xFF6B3A3C)))
      ..drawRect(
        const Rect.fromLTRB(-700, 176, 1050, 210),
        _fill(const Color(0xFF4B2529)),
      );
    for (final spot in const [
      Offset(70, 30),
      Offset(118, 52),
      Offset(166, 26),
      Offset(214, 50),
      Offset(262, 24),
      Offset(24, 54),
    ]) {
      canvas.drawCircle(spot, 5, _fill(const Color(0xFF83494A)));
    }
    _cot(canvas);
    for (var wave = 0; wave < waves; wave++) {
      final x = 222.0 + wave * 14;
      final reach = 14.0 + wave * 10;
      canvas.drawPath(
        Path()
          ..moveTo(x, 126 - reach)
          ..quadraticBezierTo(x + 9 + wave * 6, 126, x, 126 + reach),
        _line(AppColors.nightText, 5),
      );
    }
    _phone(canvas);
    canvas.drawRect(room, _fill(shade)..blendMode = BlendMode.multiply);
    if (phone == TourNurseryPhone.lamp) {
      canvas.drawRRect(_screen, _fill(shade));
    }
    canvas.restore();
  }

  static final _screen = RRect.fromLTRBR(
    274,
    49,
    330,
    139,
    const Radius.circular(7),
  );

  void _phone(Canvas canvas) {
    final stand = _line(AppColors.dayInk, 7);
    canvas
      ..drawLine(const Offset(302, 140), const Offset(302, 176), stand)
      ..drawLine(const Offset(280, 176), const Offset(324, 176), stand)
      ..drawRRect(
        RRect.fromLTRBR(268, 42, 336, 146, const Radius.circular(12)),
        _fill(AppColors.dayInk),
      )
      ..drawRRect(
        _screen,
        _fill(phone == TourNurseryPhone.code ? AppColors.day : AppColors.night),
      );
    if (phone == TourNurseryPhone.listening) {
      canvas.drawCircle(const Offset(302, 94), 14, _fill(AppColors.listening));
    }
  }

  void _cot(Canvas canvas) {
    canvas
      ..save()
      ..translate(118, 176)
      ..rotate(tilt)
      ..translate(-118, -176);
    final wood = _line(_wood, 6);
    for (var x = 30.0; x <= 206; x += 22) {
      final post = x == 30 || x == 206;
      canvas.drawLine(Offset(x, 84), Offset(x, post ? 176 : 164), wood);
    }
    canvas
      ..drawLine(const Offset(30, 84), const Offset(206, 84), wood)
      ..drawPath(
        Path()
          ..moveTo(96, 158)
          ..relativeQuadraticBezierTo(4, -36, 44, -34)
          ..relativeQuadraticBezierTo(50, 2, 56, 34)
          ..close(),
        _fill(_sleepingBag),
      );
    for (final dot in const [
      Offset(150, 140),
      Offset(172, 148),
      Offset(126, 146),
    ]) {
      canvas.drawCircle(dot, 4, _fill(_dots));
    }
    canvas
      ..drawCircle(const Offset(80, 130), 27, _fill(_skin))
      ..drawPath(
        Path()
          ..moveTo(54, 124)
          ..relativeQuadraticBezierTo(2, -24, 26, -22)
          ..relativeQuadraticBezierTo(24, -1, 26, 21)
          ..relativeQuadraticBezierTo(-12, -13, -22, -13)
          ..relativeQuadraticBezierTo(-6, 7, -12, 1)
          ..relativeQuadraticBezierTo(-12, 2, -18, 13)
          ..close(),
        _fill(_hair),
      );
    _face(canvas);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(24, 158, 212, 172, const Radius.circular(7)),
        _fill(_wood),
      )
      ..restore();
  }

  void _face(Canvas canvas) {
    final line = _line(_features, 3);
    switch (baby) {
      case TourBaby.asleep:
        for (final (x, y, width) in const [
          (64.0, 133.0, 10.0),
          (87.0, 133.0, 10.0),
          (76.0, 145.0, 8.0),
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(x, y)
              ..relativeQuadraticBezierTo(width / 2, width * .4, width, 0),
            line,
          );
        }
      case TourBaby.awake:
        canvas
          ..drawCircle(const Offset(69, 131), 3.5, _fill(_features))
          ..drawCircle(const Offset(92, 131), 3.5, _fill(_features))
          ..drawCircle(const Offset(80, 144), 4, _fill(_features));
      case TourBaby.crying:
        canvas
          ..drawPath(
            Path()
              ..moveTo(64, 128)
              ..relativeLineTo(9, 4)
              ..relativeLineTo(-9, 3)
              ..moveTo(97, 128)
              ..relativeLineTo(-9, 4)
              ..relativeLineTo(9, 3),
            line,
          )
          ..drawOval(
            const Rect.fromLTWH(72, 139, 16, 14),
            _fill(const Color(0xFF8D3A38)),
          );
        for (final x in const [60.0, 101.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(x, 140)
              ..relativeQuadraticBezierTo(-5, 8, 0, 10)
              ..relativeQuadraticBezierTo(5, -2, 0, -10),
            _fill(const Color(0xFF9FC8DC)),
          );
        }
    }
  }

  @override
  bool shouldRepaint(NurseryScenePainter oldDelegate) =>
      baby != oldDelegate.baby ||
      phone != oldDelegate.phone ||
      shade != oldDelegate.shade ||
      tilt != oldDelegate.tilt ||
      waves != oldDelegate.waves;
}

/// What the camera of the nursery phone would show: the cot from above.
class CotPicturePainter extends CustomPainter {
  const CotPicturePainter({required this.shade});

  final Color shade;

  /// The part of the drawing that always shows, in its own coordinates.
  static const _view = Rect.fromLTWH(20, 60, 350, 200);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final scale = math.max(
      size.width / _view.width,
      size.height / _view.height,
    );
    canvas
      ..save()
      ..clipRect(box)
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-_view.center.dx, -_view.center.dy)
      ..drawRect(
        const Rect.fromLTRB(-300, -300, 700, 700),
        _fill(const Color(0xFF2A1216)),
      )
      ..drawRRect(
        RRect.fromLTRBR(40, -200, 350, 530, const Radius.circular(26)),
        _fill(const Color(0xFF8A4F4A)),
      )
      ..drawRect(
        const Rect.fromLTRB(58, -200, 332, 514),
        _fill(const Color(0xFFD9958A)),
      );
    for (var y = -48.0; y < 500; y += 38) {
      for (final x in const [34.0, 330.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 26, 9),
            const Radius.circular(4.5),
          ),
          _fill(const Color(0xFFB9736A)),
        );
      }
    }
    _baby(canvas);
    canvas
      ..restore()
      ..drawRect(box, _fill(shade)..blendMode = BlendMode.multiply);
  }

  void _baby(Canvas canvas) {
    canvas.drawPath(
      Path()
        ..moveTo(156, 216)
        ..relativeQuadraticBezierTo(-34, -10, -46, -58)
        ..moveTo(234, 216)
        ..relativeQuadraticBezierTo(34, -10, 46, -58),
      _line(_skinShade, 30),
    );
    for (final hand in const [Offset(108, 146), Offset(282, 146)]) {
      canvas.drawCircle(hand, 16, _fill(const Color(0xFFFBDCD3)));
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(150, 208)
          ..relativeQuadraticBezierTo(45, -22, 90, 0)
          ..relativeQuadraticBezierTo(62, 268, -45, 272)
          ..relativeQuadraticBezierTo(-108, -4, -45, -272)
          ..close(),
        _fill(_sleepingBag),
      )
      ..drawOval(const Rect.fromLTRB(140, 90, 250, 210), _fill(_skin))
      ..drawOval(const Rect.fromLTRB(132, 143, 150, 169), _fill(_skinShade))
      ..drawOval(const Rect.fromLTRB(240, 143, 258, 169), _fill(_skinShade))
      ..drawPath(
        Path()
          ..moveTo(140, 146)
          ..relativeQuadraticBezierTo(0, -62, 55, -62)
          ..relativeQuadraticBezierTo(56, 0, 55, 62)
          ..relativeQuadraticBezierTo(-14, -34, -40, -38)
          ..relativeQuadraticBezierTo(-6, 12, -18, 0)
          ..relativeQuadraticBezierTo(-34, 2, -52, 38)
          ..close(),
        _fill(_hair),
      )
      ..drawPath(
        Path()
          ..moveTo(165, 158)
          ..relativeQuadraticBezierTo(9, 8, 18, 0)
          ..moveTo(207, 158)
          ..relativeQuadraticBezierTo(9, 8, 18, 0)
          ..moveTo(187, 187)
          ..relativeQuadraticBezierTo(8, 5, 16, 0),
        _line(_features, 3.5),
      )
      ..drawPath(
        Path()
          ..moveTo(192, 172)
          ..relativeQuadraticBezierTo(3, 4, 7, 0),
        _line(const Color(0xFFC98379), 3),
      );
  }

  @override
  bool shouldRepaint(CotPicturePainter oldDelegate) =>
      shade != oldDelegate.shade;
}

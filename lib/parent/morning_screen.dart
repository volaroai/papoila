import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/buttons.dart';
import '../ui/format.dart';
import '../ui/phone_page.dart';
import '../ui/theme.dart';
import 'night_summary.dart';

/// What happened overnight, with any time that nobody was listening first.
class MorningScreen extends StatelessWidget {
  const MorningScreen({super.key, required this.night, required this.onDone});

  final NightSummary night;
  final VoidCallback onDone;

  /// "Heard all night, except" is only fair for a short gap.
  static const _shortGap = Duration(minutes: 1);

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final missed = night.missed;
    final longest = night.longestLoud;
    String time(DateTime time) => formatTime(context, time);
    String length(Duration time) => formatDuration(text, time);
    final worstGap = night.gaps.isEmpty
        ? null
        : night.gaps.reduce((a, b) => b.length > a.length ? b : a);
    return PhonePage(
      theme: dayTheme,
      children: [
        Semantics(
          header: true,
          child: Text(
            missed == Duration.zero
                ? text.morningAllNight
                : missed < _shortGap
                ? text.morningExcept(length(missed))
                : text.morningNotHeard(length(missed)),
            style: dayTheme.textTheme.headlineLarge,
          ),
        ),
        Center(child: NightRing(night: night)),
        Expanded(
          child: Column(
            spacing: 14,
            children: [
              _Finding(
                mark: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: longest == null ? AppColors.dayInk : AppColors.loud,
                  ),
                ),
                title: longest == null && missed >= _shortGap
                    // Silence that nobody listened to is not a quiet night.
                    ? text.morningNoLoudHeard
                    : text.morningLoudTimes(night.loud.length),
                detail: longest == null
                    ? (missed >= _shortGap
                          ? text.morningNoLoudHeardText(length(missed))
                          : text.morningQuietText)
                    : (night.loud.length == 1
                          ? text.morningLoudOne
                          : text.morningLoudLongest)(
                        length(longest.length),
                        time(longest.start),
                      ),
              ),
              if (night.crying case final crying?)
                _Finding(
                  mark: const Icon(
                    Icons.child_care_rounded,
                    size: 26,
                    color: AppColors.dayInk,
                  ),
                  title: text.morningCryTimes(crying.length),
                  detail: switch (night.longestCrying) {
                    null => text.morningCryNoneText,
                    final longest =>
                      (crying.length == 1
                          ? text.morningCryOne
                          : text.morningCryLongest)(
                        length(longest.length),
                        time(longest.start),
                      ),
                  },
                ),
              _Finding(
                mark: Container(
                  width: 26,
                  height: 12,
                  decoration: worstGap == null
                      ? const BoxDecoration(color: AppColors.dayInk)
                      : const BoxDecoration(
                          border: Border.symmetric(
                            vertical: BorderSide(
                              color: AppColors.dayInk,
                              width: 7,
                            ),
                          ),
                        ),
                ),
                title: switch (night.gaps) {
                  [] => text.morningGapsNone,
                  [final gap] => text.morningGapOne(time(gap.start)),
                  _ => text.morningGapMany(night.gaps.length),
                },
                detail: worstGap == null
                    ? text.morningGapsNoneText
                    : night.gaps.length == 1
                    ? text.morningGapOneText(length(worstGap.length))
                    : text.morningGapManyText(
                        length(worstGap.length),
                        time(worstGap.start),
                      ),
              ),
            ],
          ),
        ),
        AppButton(
          label: text.morningDone,
          look: ButtonLook.main,
          height: 64,
          onPressed: onDone,
        ),
      ],
    );
  }
}

class _Finding extends StatelessWidget {
  const _Finding({
    required this.mark,
    required this.title,
    required this.detail,
  });

  final Widget mark;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        SizedBox.square(dimension: 26, child: Center(child: mark)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: dayTheme.textTheme.titleSmall),
              Text(detail, style: dayTheme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The night as a ring that starts and ends at the bottom. Solid where the
/// nursery was heard, broken where it was not.
class NightRing extends StatelessWidget {
  const NightRing({super.key, required this.night});

  final NightSummary night;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    String time(DateTime time) => formatTime(context, time);
    final heard = Duration(minutes: (night.heard.inSeconds / 60).round());
    return Semantics(
      image: true,
      label: text.morningRing(time(night.start), time(night.end)),
      child: ExcludeSemantics(
        child: SizedBox(
          width: 350,
          // A third finding needs the room.
          height: math.min(
            night.crying == null ? 350 : 310,
            circleHeight(context),
          ),
          child: FittedBox(
            child: CustomPaint(
              size: const Size.square(350),
              painter: _RingPainter(
                night: night,
                time: time,
                total: text.durationHoursMinutes(
                  heard.inHours,
                  heard.inMinutes % 60,
                ),
                caption: text.morningListening,
              ),
            ),
          ),
        ),
      ),
    );
  }

  static double circleHeight(BuildContext context) =>
      MediaQuery.sizeOf(context).height * 350 / 844;
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.night,
    required this.time,
    required this.total,
    required this.caption,
  });

  final NightSummary night;
  final String Function(DateTime) time;
  final String total;
  final String caption;

  static const _radius = 116.0;
  static const _center = Offset(175, 175);
  static const _start = math.pi * 7 / 12;
  static const _sweep = math.pi * 11 / 6;

  /// A 20 second gap would be invisible at its true size.
  static const _smallestGap = .19;

  double _angle(DateTime at) {
    final share =
        at.difference(night.start).inMilliseconds /
        math.max(1, night.length.inMilliseconds);
    return _start + _sweep * share.clamp(0, 1);
  }

  Offset _at(double angle, double radius) =>
      _center + Offset(math.cos(angle), math.sin(angle)) * radius;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = AppColors.dayInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22;
    final circle = Rect.fromCircle(center: _center, radius: _radius);
    var from = _start;
    void solidUntil(double to) {
      if (to > from) canvas.drawArc(circle, from, to - from, false, line);
    }

    for (final gap in night.gaps) {
      final begin = _angle(gap.start);
      final end = _angle(gap.start.add(gap.length));
      final widen = math.max(0, _smallestGap - (end - begin)) / 2;
      solidUntil(begin - widen);
      from = math.max(from, end + widen);
    }
    solidUntil(_start + _sweep);

    for (final loud in night.loud) {
      final at = _at(_angle(loud.start), _radius);
      canvas
        ..drawCircle(at, 19.5, Paint()..color = AppColors.day)
        ..drawCircle(at, 14.5, Paint()..color = AppColors.loud);
    }

    _text(canvas, total, 36, FontWeight.w800, _center - const Offset(0, 12));
    _text(canvas, caption, 18, FontWeight.w400, _center + const Offset(0, 22));

    // The ends of the night, then gaps before noises, while there is room.
    final taken = <Rect>[
      Rect.fromCenter(center: _center, width: 150, height: 76),
    ];
    void label(DateTime at, {bool end = false}) {
      final angle = _angle(at);
      final weight = end ? FontWeight.w400 : FontWeight.w700;
      final painter = _layout(time(at), 16, weight);
      final spot = end
          ? Offset(at == night.start ? 122 : 228, 321)
          : _labelSpot(angle, painter.size);
      final box = Rect.fromCenter(
        center: spot,
        width: painter.width,
        height: painter.height,
      );
      if (taken.any((other) => other.overlaps(box.inflate(3)))) return;
      taken.add(box);
      painter.paint(canvas, box.topLeft);
    }

    label(night.start, end: true);
    label(night.end, end: true);
    for (final gap in night.gaps) {
      label(gap.start);
    }
    for (final loud in night.loud) {
      label(loud.start);
    }
  }

  /// Just outside the ring, pushed out by however wide the words are.
  Offset _labelSpot(double angle, Size size) => _at(
    angle,
    _radius +
        24 +
        (math.cos(angle) * size.width / 2).abs() +
        (math.sin(angle) * size.height / 2).abs(),
  );

  TextPainter _layout(String words, double size, FontWeight weight) =>
      TextPainter(
        text: TextSpan(
          text: words,
          style: TextStyle(
            fontFamily: appFont,
            fontSize: size,
            fontWeight: weight,
            letterSpacing: size > 30 ? -1 : 0,
            color: AppColors.dayInk,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  void _text(
    Canvas canvas,
    String words,
    double size,
    FontWeight weight,
    Offset center,
  ) {
    final painter = _layout(words, size, weight);
    painter.paint(canvas, center - painter.size.center(Offset.zero));
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      night != oldDelegate.night || total != oldDelegate.total;
}

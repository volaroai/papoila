import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';
import '../tour/tour_button.dart';
import 'model.dart';
import 'strings.dart';
import 'widgets.dart';

class RoleScreen extends StatelessWidget {
  const RoleScreen({
    super.key,
    required this.sample,
    required this.onChosen,
    this.onTour,
    this.footer,
  });

  final bool sample;
  final ValueChanged<PhoneRole> onChosen;
  final VoidCallback? onTour;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => SetupPage(
    sample: sample,
    children: [
      SetupTitle(context.strings.setupRoleTitle),
      Expanded(
        child: _RoleCard(
          title: context.strings.setupRoleNursery,
          detail: context.strings.setupRoleNurseryDetail,
          background: AppColors.dayInk,
          ink: AppColors.nightText,
          picture: const _CotPainter(),
          onTap: () => onChosen(PhoneRole.nursery),
        ),
      ),
      Expanded(
        child: _RoleCard(
          title: context.strings.setupRoleParent,
          detail: context.strings.setupRoleParentDetail,
          background: AppColors.dayCard,
          ink: AppColors.dayInk,
          picture: const _PhonePainter(),
          onTap: () => onChosen(PhoneRole.parent),
        ),
      ),
      if (onTour case final onTour?) TourButton(onPressed: onTour),
      Text(context.strings.setupRoleFootnote, textAlign: TextAlign.center),
      ?footer,
    ],
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.title,
    required this.detail,
    required this.background,
    required this.ink,
    required this.picture,
    required this.onTap,
  });

  final String title;
  final String detail;
  final Color background;
  final Color ink;
  final CustomPainter picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: background,
      borderRadius: BorderRadius.circular(32),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The picture gives way when large text needs the room.
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: CustomPaint(painter: picture),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    title,
                    style: dayTheme.textTheme.headlineSmall!.copyWith(
                      color: ink,
                    ),
                  ),
                  Text(
                    detail,
                    style: dayTheme.textTheme.bodyLarge!.copyWith(color: ink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Draws on the design's 350 by 150 grid, scaled to fit.
abstract class _GridPainter extends CustomPainter {
  const _GridPainter();

  void draw(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 350).clamp(0.0, size.height / 150);
    canvas
      ..translate((size.width - 350 * scale) / 2, 0)
      ..scale(scale);
    draw(canvas);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CotPainter extends _GridPainter {
  const _CotPainter();

  @override
  void draw(Canvas canvas) {
    Paint line(Color color) => Paint()
      ..color = color
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final cot = line(AppColors.listening);
    for (final y in const [60.0, 124.0]) {
      canvas.drawLine(Offset(40, y), Offset(216, y), cot);
    }
    for (final x in const [40.0, 216.0]) {
      canvas.drawLine(Offset(x, 40), Offset(x, 140), cot);
    }
    for (final x in const [69.0, 98.0, 128.0, 157.0, 187.0]) {
      canvas.drawLine(Offset(x, 60), Offset(x, 124), cot);
    }
    final phone = line(AppColors.nightText);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(262, 26, 308, 114, const Radius.circular(9)),
        phone,
      )
      ..drawCircle(const Offset(285, 44), 6, Paint()..color = AppColors.dayInk)
      ..drawLine(const Offset(240, 140), const Offset(330, 140), phone)
      ..drawLine(const Offset(285, 114), const Offset(285, 140), phone);
  }
}

class _PhonePainter extends _GridPainter {
  const _PhonePainter();

  @override
  void draw(Canvas canvas) {
    const centre = Offset(175, 58);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(126, -30, 224, 134, const Radius.circular(18)),
        Paint()..color = AppColors.dayInk,
      )
      ..drawCircle(centre, 30, Paint()..color = AppColors.listening)
      ..drawCircle(
        centre,
        39,
        Paint()
          ..color = AppColors.listening.withValues(alpha: .6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }
}

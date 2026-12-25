import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/theme.dart';

/// The way back into the tour, on the pink screens before a night.
class TourButton extends StatelessWidget {
  const TourButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final styles = dayTheme.textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.listening,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                spacing: 16,
                children: [
                  const CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.dayInk,
                    foregroundColor: AppColors.nightText,
                    child: Icon(Icons.play_arrow_rounded, size: 32),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(text.tourTake, style: styles.titleLarge),
                        Text(text.tourTitle, style: styles.bodyMedium),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

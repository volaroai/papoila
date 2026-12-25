import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';

/// A time of day, in the 12 or 24 hour style this phone is set to.
String formatTime(BuildContext context, DateTime time, {bool seconds = false}) {
  final locale = Localizations.localeOf(context).toString();
  final format = MediaQuery.alwaysUse24HourFormatOf(context)
      ? (seconds ? DateFormat.Hms(locale) : DateFormat.Hm(locale))
      : (seconds ? DateFormat.jms(locale) : DateFormat.jm(locale));
  return format.format(time);
}

/// A length of time in words, rounded to what matters: "20 seconds",
/// "6 minutes", "2 hours".
String formatDuration(AppText text, Duration time) {
  if (time.inSeconds < 60) return text.durationSeconds(time.inSeconds);
  final minutes = (time.inSeconds / 60).round();
  if (minutes < 60) return text.durationMinutes(minutes);
  return minutes % 60 == 0
      ? text.durationHours(minutes ~/ 60)
      : text.durationHoursMinutes(minutes ~/ 60, minutes % 60);
}

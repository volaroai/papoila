import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  /// Black, so that an OLED screen gives off no light around the circle.
  static const night = Color(0xFF000000);
  static const nightCard = Color(0xFF1E0F12);
  static const nightCardRaised = Color(0xFF38201F);
  static const nightLine = Color(0xFF4A2D32);
  static const nightText = Color(0xFFFBE3DE);
  static const nightMuted = Color(0xFFC79E99);

  static const day = Color(0xFFF8C6BC);
  static const dayCard = Color(0xFFFDE8E3);
  static const dayInk = Color(0xFF2B0A12);

  /// The nursery is being heard.
  static const listening = Color(0xFFF0998C);
  static const loud = Color(0xFFFF5E4D);

  /// Contact with the nursery is lost. Never use yellow for anything else; the
  /// test alarm may, because it shows what losing contact looks like.
  static const lostContact = Color(0xFFFFD92E);
  static const lostContactInk = Color(0xFF1A1400);
}

const appFont = 'Atkinson Hyperlegible Next';

/// Black screens: everything a parent or the nursery phone shows at night.
final ThemeData nightTheme = _theme(
  brightness: Brightness.dark,
  ground: AppColors.night,
  card: AppColors.nightCard,
  ink: AppColors.nightText,
  muted: AppColors.nightMuted,
  line: AppColors.nightLine,
  accent: AppColors.listening,
  onAccent: AppColors.dayInk,
);

/// Pink screens: setting up in the evening, and the morning report.
final ThemeData dayTheme = _theme(
  brightness: Brightness.light,
  ground: AppColors.day,
  card: AppColors.dayCard,
  ink: AppColors.dayInk,
  muted: AppColors.dayInk,
  line: AppColors.dayInk,
  accent: AppColors.dayInk,
  onAccent: AppColors.nightText,
);

/// The yellow screen, for lost contact and for the test alarm.
final ThemeData lostContactTheme = _theme(
  brightness: Brightness.light,
  ground: AppColors.lostContact,
  card: AppColors.lostContact,
  ink: AppColors.lostContactInk,
  muted: AppColors.lostContactInk,
  line: AppColors.lostContactInk,
  accent: AppColors.lostContactInk,
  onAccent: AppColors.lostContact,
);

ThemeData _theme({
  required Brightness brightness,
  required Color ground,
  required Color card,
  required Color ink,
  required Color muted,
  required Color line,
  required Color accent,
  required Color onAccent,
}) => ThemeData(
  brightness: brightness,
  fontFamily: appFont,
  scaffoldBackgroundColor: ground,
  colorScheme: ColorScheme(
    brightness: brightness,
    primary: accent,
    onPrimary: onAccent,
    secondary: accent,
    onSecondary: onAccent,
    error: AppColors.loud,
    onError: AppColors.dayInk,
    surface: ground,
    onSurface: ink,
    surfaceContainer: card,
    onSurfaceVariant: muted,
    outline: line,
  ),
  textTheme: _textTheme.apply(bodyColor: ink, displayColor: ink),
  appBarTheme: AppBarTheme(
    systemOverlayStyle: brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark,
  ),
);

const _textTheme = TextTheme(
  // One idea filling the screen: "Not listening".
  displayLarge: TextStyle(
    fontSize: 82,
    height: .95,
    fontWeight: FontWeight.w800,
    letterSpacing: -3.3,
  ),
  displayMedium: TextStyle(
    fontSize: 72,
    height: .98,
    fontWeight: FontWeight.w800,
    letterSpacing: -2.2,
  ),
  // The word inside the circle.
  displaySmall: TextStyle(
    fontSize: 45,
    height: 1.05,
    fontWeight: FontWeight.w800,
    letterSpacing: -.9,
  ),
  // The title of a setup or morning screen.
  headlineLarge: TextStyle(
    fontSize: 42,
    height: 1.02,
    fontWeight: FontWeight.w800,
    letterSpacing: -1.3,
  ),
  headlineMedium: TextStyle(
    fontSize: 32,
    height: 1.05,
    fontWeight: FontWeight.w800,
    letterSpacing: -.6,
  ),
  headlineSmall: TextStyle(
    fontSize: 26,
    height: 1.2,
    fontWeight: FontWeight.w700,
  ),
  titleLarge: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w700),
  titleMedium: TextStyle(
    fontSize: 21,
    height: 1.3,
    fontWeight: FontWeight.w600,
  ),
  titleSmall: TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w700),
  bodyLarge: TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w400),
  bodyMedium: TextStyle(
    fontSize: 17,
    height: 1.35,
    fontWeight: FontWeight.w400,
  ),
  bodySmall: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w400),
  labelLarge: TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w700),
);

/// The font's licence asks to travel with it. Call once, before the first
/// screen, so that it shows on the licences page.
void registerFontLicence() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(const [
    appFont,
  ], await rootBundle.loadString('assets/fonts/OFL.txt'));
});

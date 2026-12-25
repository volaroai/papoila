import 'package:material_ui/material_ui.dart';

import '../light.dart';
import '../ui/theme.dart';
import 'nursery_status.dart';

// The night colours turned down until they no longer light a dark room.
const _dimMark = Color(0xFF7A2F2B);
const _dimText = Color(0xFFA86A62);
const _dimLostContact = Color(0xFF9A8019);

/// Red rather than amber: yellow already means that contact is lost.
const _redLight = Color(0xFFC4301F);

final _restingTheme = _nightThemeWith(
  ground: AppColors.night,
  text: _dimText,
  line: AppColors.nightLine,
);

/// The screen itself is the lamp. The phone's backlight carries the
/// brightness, so the colour stays full.
ThemeData _lampTheme(NurseryLight light) {
  final ground = switch (light.source) {
    LightSource.redScreen => _redLight,
    LightSource.warmScreen => LightColour.warm.color,
    _ => LightColour.white.color,
  };
  final ink = ground.computeLuminance() > .18
      ? AppColors.dayInk
      : AppColors.nightText;
  return _nightThemeWith(ground: ground, text: ink, line: ink);
}

ThemeData _nightThemeWith({
  required Color ground,
  required Color text,
  required Color line,
}) => nightTheme.copyWith(
  scaffoldBackgroundColor: ground,
  colorScheme: nightTheme.colorScheme.copyWith(
    surface: ground,
    onSurface: text,
    onSurfaceVariant: text,
    outline: line,
  ),
  textTheme: nightTheme.textTheme.apply(bodyColor: text, displayColor: text),
);

/// How the whole nursery screen is coloured in one of its states.
class NurseryLook {
  const NurseryLook._({
    required this.page,
    required this.mark,
    required this.title,
    this.notice,
    this.lamp = false,
  });

  factory NurseryLook.of({
    required NurseryHealth health,
    required bool awake,
    required NurseryLight? light,
  }) {
    final lost =
        health == NurseryHealth.noContact ||
        health == NurseryHealth.microphoneStopped;
    // Someone is looking, so say it with the whole screen. While nobody is,
    // yellow words are enough: a bright screen would only wake the baby, and
    // the parent phone is the one that rings.
    if (lost && awake) {
      return NurseryLook._(
        page: lostContactTheme,
        mark: AppColors.lostContactInk,
        title: AppColors.lostContactInk,
      );
    }
    final uncertain = health != NurseryHealth.listening;
    final lamp = light != null && light.source.isScreen;
    if (awake || lamp) {
      return NurseryLook._(
        page: lamp ? _lampTheme(light) : nightTheme,
        mark: uncertain ? AppColors.lostContact : AppColors.listening,
        title: uncertain ? AppColors.lostContact : AppColors.nightText,
        notice: dayTheme,
        lamp: lamp,
      );
    }
    return NurseryLook._(
      page: _restingTheme,
      mark: uncertain ? _dimLostContact : _dimMark,
      title: uncertain ? _dimLostContact : _dimText,
    );
  }

  final ThemeData page;

  /// The dot or broken ring.
  final Color mark;

  /// The word that names the state.
  final Color title;

  /// The theme of a filled notice. Null draws only its outline on the page.
  final ThemeData? notice;

  /// The screen lights the room. The state then sits on black, where a pink
  /// circle and yellow words look the same as on every other night.
  final bool lamp;
}

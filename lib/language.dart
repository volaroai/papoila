import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'host.dart';
import 'l10n/app_text.dart';

/// The language of the whole app, alarms included. Null follows the phone.
class Language extends ValueNotifier<Locale?> {
  Language(this.host) : super(null);

  final Host host;
  final _store = SharedPreferencesAsync();

  /// Each language in its own words, so it can be found by who needs it.
  static const names = {'en': 'English', 'fr': 'Français', 'pt': 'Português'};

  Future<void> load() async {
    final code = await _store.getString('language');
    if (names.containsKey(code)) value = Locale(code!);
  }

  Future<void> choose(String? code) async {
    value = code == null ? null : Locale(code);
    if (code == null) {
      await _store.remove('language');
    } else {
      await _store.setString('language', code);
    }
    // The alarm rings from outside Flutter and needs to know too.
    await host.setLanguage(code);
  }

  /// The first of the phone's languages that the app speaks, else English.
  static Locale resolve(List<Locale>? wanted, Iterable<Locale> _) {
    for (final locale in wanted ?? const <Locale>[]) {
      for (final ours in AppText.supportedLocales) {
        if (ours.languageCode == locale.languageCode) return ours;
      }
    }
    return const Locale('en');
  }
}

import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'host.dart';
import 'language.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicence();
  final host = NativeHost();
  // A surprise in the middle of the night belongs in the night log.
  PlatformDispatcher.instance.onError = (error, stack) {
    host.log('dart_error', {'error': '$error', 'stack': '$stack'});
    return true;
  };
  final language = Language(host);
  try {
    await language.load();
  } catch (error) {
    await host.log('settings_error', {'error': '$error'});
  }
  runApp(NightApp(host: host, language: language));
}

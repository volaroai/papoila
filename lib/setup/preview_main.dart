import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../licences.dart';
import '../ui/theme.dart';
import 'flow.dart';
import 'sample_services.dart';
import 'scan_screen.dart';

/// The setup screens on their own, with sample data:
///
///     flutter run -t lib/setup/preview_main.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicences();
  final services = SampleSetupServices(
    scannedAfter: const Duration(seconds: 8),
  );
  runApp(
    MaterialApp(
      title: 'Setup preview',
      theme: nightTheme,
      supportedLocales: AppText.supportedLocales,
      localizationsDelegates: const [
        AppText.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: SetupFlow(
        services: services,
        viewfinder: sampleViewfinder,
        sampleCode: SampleSetupServices.codePayload,
        // Until the nursery and parent screens are joined up, both roads end
        // at the list of phones.
        onStart: (context, role) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => FamilyAccess(desk: services)),
        ),
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/theme.dart';
import 'nursery_samples.dart';
import 'nursery_screen.dart';
import 'nursery_status.dart';

/// Shows every nursery state on a real phone, with nothing being monitored.
/// Swipe to the next one: `flutter run -t lib/nursery/nursery_preview.dart`.
void main() => runApp(const NurseryPreview());

class NurseryPreview extends StatefulWidget {
  const NurseryPreview({super.key});

  @override
  State<NurseryPreview> createState() => _NurseryPreviewState();
}

class _NurseryPreviewState extends State<NurseryPreview> {
  // Time stands still here, so each example keeps the state it shows.
  final _now = DateTime.now();
  late final _nights = [
    for (final device in NurseryDevice.values)
      for (final status in nurserySamples(device, _now).values)
        ValueNotifier(status),
  ];

  @override
  void dispose() {
    for (final night in _nights) {
      night.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: nightTheme,
    localizationsDelegates: const [
      AppText.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppText.supportedLocales,
    home: PageView(
      children: [
        for (final night in _nights)
          NurseryScreen(
            status: night,
            now: () => _now,
            onStop: () {},
            onLight: (light) =>
                night.value = night.value.copyWith(light: () => light),
            onCameraOn: () =>
                night.value = night.value.copyWith(camera: NurseryCamera.on),
            onCameraSide: (side) =>
                night.value = night.value.withCameraSide(side),
          ),
      ],
    ),
  );
}

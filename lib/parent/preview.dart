// A pretend night, to try the parent screens without a second phone:
//
//     flutter run -t lib/parent/preview.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../crying.dart';
import '../l10n/app_text.dart';
import '../licences.dart';
import '../ui/theme.dart';
import 'lock_screen.dart';
import 'morning_screen.dart';
import 'night_summary.dart';
import 'parent_screen.dart';
import 'parent_status.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicences();
  runApp(
    MaterialApp(
      title: 'Parent screens',
      theme: nightTheme,
      supportedLocales: AppText.supportedLocales,
      localizationsDelegates: const [
        AppText.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: const _Preview(),
    ),
  );
}

ParentStatus sampleStatus() => ParentStatus(
  at: clock.now(),
  sinceContact: const Duration(seconds: 1),
  sinceFrame: Duration.zero,
  level: .4,
  cryWatch: CryWatch.on,
  battery: 82,
  charging: true,
  network: Network.homeWifi,
  alarmReady: true,
  abilities: ParentAbility.values.toSet(),
  alarmTestedAt: clock.now().subtract(const Duration(hours: 6)),
);

NightSummary sampleNight(DateTime start) => NightSummary(
  start: start,
  end: start.add(const Duration(hours: 9, minutes: 12)),
  loud: [
    NightSpan(
      start.add(const Duration(minutes: 164)),
      const Duration(minutes: 2),
    ),
    NightSpan(
      start.add(const Duration(minutes: 311)),
      const Duration(minutes: 6),
    ),
    NightSpan(
      start.add(const Duration(minutes: 507)),
      const Duration(minutes: 1),
    ),
  ],
  crying: [
    NightSpan(
      start.add(const Duration(minutes: 311)),
      const Duration(minutes: 5),
    ),
  ],
  gaps: [
    NightSpan(
      start.add(const Duration(minutes: 396)),
      const Duration(seconds: 20),
    ),
  ],
);

/// Stands in for the real monitoring.
class SampleMonitor extends ValueNotifier<ParentStatus>
    implements ParentControls {
  SampleMonitor() : super(sampleStatus()) {
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (connected) {
        _lastContact = clock.now().subtract(const Duration(seconds: 1));
        update((s) => s.copyWith(level: .2 + _random.nextDouble() * .8));
      }
      final lost = clock.now().difference(_lastContact) >= value.alarmAfter;
      if (lost != _lost) {
        _lost = lost;
        update((s) => s.copyWith(alarmRinging: lost));
      }
    });
  }

  final _random = math.Random();
  late final Timer _timer;
  var _lastContact = clock.now();
  bool _lost = false;
  bool connected = true;

  void update(ParentStatus Function(ParentStatus) change) {
    final now = clock.now();
    value = change(value).copyWith(
      at: now,
      sinceContact: () => now.difference(_lastContact),
      sinceFrame: () =>
          connected ? Duration.zero : now.difference(_lastContact),
    );
  }

  @override
  void reconnect() => connected = true;

  @override
  void hush(Duration time) =>
      update((s) => s.copyWith(hushedUntil: () => clock.now().add(time)));

  @override
  void setNightBoost(bool on) => update((s) => s.copyWith(nightBoost: on));

  @override
  void setNightLight(bool on) => update((s) => s.copyWith(nightLight: on));

  @override
  void setNightLightLevel(double level) {}

  @override
  void setNightLightFlash(bool flash) =>
      update((s) => s.copyWith(nightLightFlash: flash));

  @override
  void switchCamera() {}

  @override
  void spotCrying(bool on) =>
      update((s) => s.copyWith(cryWatch: on ? CryWatch.on : CryWatch.off));

  @override
  void setWhiteNoise(bool on) => update((s) => s.copyWith(whiteNoise: on));

  @override
  void silenceAlarm() => update((s) => s.copyWith(alarmRinging: false));

  @override
  void stop() {}

  @override
  void talk(bool on) {}

  @override
  void watch(bool on) {}

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}

class _Preview extends StatefulWidget {
  const _Preview();

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  final _monitor = SampleMonitor();

  @override
  void dispose() {
    _monitor.dispose();
    super.dispose();
  }

  Map<String, VoidCallback> get _events => {
    'Reset': () {
      _monitor.reconnect();
      _monitor.update((_) => sampleStatus());
    },
    'Noise': () => _monitor.update(
      (s) =>
          s.copyWith(loudSince: () => s.loudSince == null ? clock.now() : null),
    ),
    'Crying': () => _monitor.update(
      (s) => s.copyWith(
        cryingSince: () => s.cryingSince == null ? clock.now() : null,
      ),
    ),
    'Unplug': () => _monitor.update(
      (s) => s.copyWith(
        charging: !s.charging!,
        unpluggedAt: clock.now,
        batteryLeft: () => const Duration(hours: 2),
      ),
    ),
    'Camera': () =>
        _monitor.update((s) => s.copyWith(cameraRunning: !s.cameraRunning)),
    'Lose contact': () => _monitor.connected = false,
    'Lock screen': () => _open(
      Scaffold(
        body: Center(
          child: ValueListenableBuilder(
            valueListenable: _monitor,
            builder: (_, status, _) => LockScreenCard(status: status),
          ),
        ),
      ),
    ),
    'Morning': () => _open(
      Builder(
        builder: (context) => MorningScreen(
          night: sampleNight(DateTime(2026, 12, 23, 21, 4)),
          onDone: () => Navigator.of(context).pop(),
        ),
      ),
    ),
  };

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: ParentScreen(
          status: _monitor,
          controls: _monitor,
          picture: const ColoredBox(
            color: Color(0xFF8A4F4A),
            child: Center(child: Text('Live video goes here')),
          ),
        ),
      ),
      Material(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final MapEntry(key: name, value: run) in _events.entries)
                TextButton(onPressed: run, child: Text(name)),
            ],
          ),
        ),
      ),
    ],
  );
}

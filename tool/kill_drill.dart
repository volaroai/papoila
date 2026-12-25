import 'package:flutter/widgets.dart';
import 'package:night_test/host.dart';

/// Arms the alarms with no nursery phone, then lets the app be killed.
/// Run by tool/android_kill_drill.sh.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final host = NativeHost();
  await host.scheduleFault(Fault.kill, const Duration(seconds: 40));
  await host.startParent(AlarmTimings.quickCheck, backupNotification: false);
  while (true) {
    await host.beat();
    await host.log('beat', {'ok': true, 'drill': true});
    await Future<void>.delayed(const Duration(seconds: 5));
  }
}

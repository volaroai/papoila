import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/nursery/nursery_marks.dart';
import 'package:night_test/nursery/nursery_samples.dart';
import 'package:night_test/nursery/nursery_screen.dart';
import 'package:night_test/nursery/nursery_status.dart';
import 'package:night_test/ui/buttons.dart';
import 'package:night_test/ui/theme.dart';

import '../support/screens.dart';

void main() {
  final start = DateTime(2026, 12, 23, 3, 12);
  late DateTime now;
  late int stops;
  late ValueNotifier<NurseryStatus> status;

  setUpAll(loadFonts);

  setUp(() {
    now = start;
    stops = 0;
  });

  Future<void> show(
    WidgetTester tester,
    NurseryDevice device,
    String sample, {
    double textScale = 1,
    Size size = designPhone,
    Locale locale = const Locale('en'),
  }) async {
    status = ValueNotifier(nurserySamples(device, start)[sample]!);
    await showScreen(
      tester,
      NurseryScreen(
        status: status,
        now: () => now,
        onStop: () => stops++,
        onLight: (light) =>
            status.value = status.value.copyWith(light: () => light),
        onCameraOn: () {},
        onCameraSide: (side) =>
            status.value = status.value.withCameraSide(side),
      ),
      size: size,
      locale: locale,
      textScale: textScale,
    );
  }

  Future<void> rest(WidgetTester tester) async {
    await tester.pump(NurseryScreen.awakeFor);
    await tester.pump(const Duration(seconds: 1));
  }

  Color ground(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor;

  testWidgets('every state looks as intended', (tester) async {
    for (final device in NurseryDevice.values) {
      for (final sample in nurserySamples(device, start).keys) {
        await show(tester, device, sample);
        await rest(tester);
        await expectPicture('${device.name}_$sample');
        await tester.pumpWidget(const SizedBox());
      }
    }
    await show(tester, NurseryDevice.iphone, 'listening');
    await expectPicture('iphone_listening_touched');
    await show(tester, NurseryDevice.iphone, 'no_contact');
    await expectPicture('iphone_no_contact_touched');
  });

  testWidgets('stops saying listening when nothing new arrives', (
    tester,
  ) async {
    await show(tester, NurseryDevice.iphone, 'listening');
    expect(find.text('Listening'), findsOneWidget);
    now = start.add(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Listening'), findsNothing);
    expect(find.byType(BreathingDot), findsNothing);
    expect(find.byType(BrokenRing), findsOneWidget);
  });

  testWidgets('a lost link lights the room only when someone touches it', (
    tester,
  ) async {
    await show(tester, NurseryDevice.iphone, 'no_contact');
    await rest(tester);
    expect(find.text('No contact'), findsOneWidget);
    expect(find.byType(BreathingDot), findsNothing);
    expect(ground(tester), AppColors.night);
    await tester.tapAt(const Offset(195, 100));
    await tester.pump();
    expect(ground(tester), AppColors.lostContact);
    await rest(tester);
    expect(ground(tester), AppColors.night);
  });

  testWidgets('yellow is never used while the room is heard', (tester) async {
    for (final sample in [
      'unplugged',
      'camera_stopped',
      'red_light',
      'white_light',
    ]) {
      for (final device in NurseryDevice.values) {
        await show(tester, device, sample);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(BreathingDot), findsOneWidget);
        expect(ground(tester), isNot(AppColors.lostContact));
      }
    }
  });

  testWidgets('the first touch on a resting screen only wakes it', (
    tester,
  ) async {
    await show(tester, NurseryDevice.iphone, 'listening');
    final light = tester.getCenter(find.text('Light'));
    await rest(tester);
    await tester.tapAt(light);
    await tester.pump();
    expect(find.text('Off'), findsNothing);
    await tester.tapAt(light);
    await tester.pump();
    expect(find.text('Off'), findsOneWidget);
    await rest(tester);
    expect(find.text('Off'), findsNothing);
  });

  testWidgets('the flash is off until asked for, dims, and stays with '
      'either camera', (tester) async {
    await show(tester, NurseryDevice.android, 'listening');
    expect(status.value.light, isNull);
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.tap(find.text('Flash'));
    await tester.pump();
    final gentle = status.value.light!.brightness;
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pump();
    expect(status.value.light!.brightness, greaterThan(gentle));
    await tester.pump(const Duration(milliseconds: 300));
    await expectPicture('android_flash_choice');
    await tester.tap(find.text('Switch to front camera'));
    await tester.pump();
    expect(status.value.light!.source, LightSource.flash);
    await tester.tap(find.text('Red'));
    await tester.pump();
    await tester.tap(find.text('Switch to rear camera'));
    await tester.pump();
    expect(status.value.light, isNull, reason: 'the screen faces away');
    expect(find.text('Flash'), findsOneWidget);
  });

  testWidgets('no slider for a flash that cannot dim, no choice without one', (
    tester,
  ) async {
    await show(tester, NurseryDevice.android, 'flash');
    await tester.tap(find.text('Light is on'));
    status.value = status.value.copyWith(flash: FlashSupport.onOff);
    await tester.pump();
    expect(find.text('Flash'), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    status.value = status.value.copyWith(
      light: () => null,
      flash: FlashSupport.none,
    );
    await tester.pump();
    expect(find.text('Flash'), findsNothing);
    expect(find.text('Light'), findsNothing);
    await tester.tap(find.text('Switch to front camera'));
    await tester.pump();
    expect(find.text('White'), findsOneWidget);
    expect(find.text('Flash'), findsNothing);
  });

  testWidgets('switches between the rear and the front camera', (tester) async {
    await show(tester, NurseryDevice.android, 'listening');
    await tester.tap(find.text('Switch to front camera'));
    await tester.pump();
    await tester.tap(find.text('Switch to rear camera'));
    await tester.pump();
    expect(find.text('Switch to front camera'), findsOneWidget);
  });

  testWidgets('offers no camera switch while the camera is stopped', (
    tester,
  ) async {
    await show(tester, NurseryDevice.android, 'camera_stopped');
    expect(find.textContaining('Switch to'), findsNothing);
    expect(find.text('Turn the camera on'), findsOneWidget);
  });

  testWidgets('a tap does not stop the night, a hold does', (tester) async {
    await show(tester, NurseryDevice.android, 'listening');
    await tester.tap(find.byType(HoldButton));
    await tester.pump(const Duration(seconds: 3));
    expect(stops, 0);
    final hold = await tester.startGesture(
      tester.getCenter(find.byType(HoldButton)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 1300));
    expect(stops, 1);
    await hold.up();
  });

  testWidgets('everything wrong still fits with text at twice the size', (
    tester,
  ) async {
    await show(tester, NurseryDevice.android, 'everything_wrong', textScale: 2);
    await tester.scrollUntilVisible(
      find.byType(HoldButton),
      200,
      scrollable: find.byType(Scrollable),
    );
    expect(tester.takeException(), isNull);
  });
}

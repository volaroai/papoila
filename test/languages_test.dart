import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/crying.dart';
import 'package:night_test/home_screen.dart';
import 'package:night_test/host.dart' show Fault;
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/language.dart';
import 'package:night_test/new_version.dart';
import 'package:night_test/night/settings.dart';
import 'package:night_test/nursery/nursery_samples.dart';
import 'package:night_test/nursery/nursery_screen.dart';
import 'package:night_test/nursery/nursery_status.dart';
import 'package:night_test/parent/morning_screen.dart';
import 'package:night_test/parent/parent_screen.dart';
import 'package:night_test/parent/parent_status.dart';
import 'package:night_test/parent/preview.dart';
import 'package:night_test/setup/code_screen.dart';
import 'package:night_test/setup/family_screen.dart';
import 'package:night_test/setup/flow.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/setup/permissions_screen.dart';
import 'package:night_test/setup/role_screen.dart';
import 'package:night_test/setup/sample_services.dart';
import 'package:night_test/setup/scan_screen.dart';
import 'package:night_test/setup/test_alarm_screen.dart';
import 'package:night_test/setup/trouble_view.dart';
import 'package:night_test/setup/type_screen.dart';
import 'package:night_test/tools/test_plan.dart';
import 'package:night_test/tools/test_tools.dart';
import 'package:night_test/tour/tour_screen.dart';
import 'package:night_test/trouble.dart';

import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'support/family.dart';
import 'support/own_network.dart';
import 'support/fakes.dart';
import 'support/screens.dart';
import 'support/tour.dart';

/// A word too long for its line is broken in the middle, with no exception.
void expectWholeWords(WidgetTester tester, String where) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    // Cut short on purpose.
    if (paragraph.maxLines != null ||
        paragraph.overflow == TextOverflow.ellipsis) {
      continue;
    }
    expect(
      paragraph.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(paragraph.size.width + .5),
      reason: '$where: ${paragraph.text.toPlainText()}',
    );
  }
}

class _Versions extends NewVersions {
  _Versions(FakeHost host, this.wanted)
    : super(host: host, settings: Settings());

  final bool? wanted;

  @override
  bool get undecided => wanted == null;

  @override
  String? get newer => '10.10.10';
}

class _NoWifi extends SampleSetupServices {
  @override
  Future<String?> wifiAddress() async => null;
}

class _OwnNetwork extends _NoWifi {
  _OwnNetwork({this.canJoin = false});

  final bool canJoin;

  @override
  late final ownNetwork = FakeOwnNetwork(canJoin: canJoin);

  @override
  Stream<List<NightCheck>> watchChecks() => Stream.value(const [
    NightCheck.problem(CheckKind.connection, CheckProblem.noWifi),
  ]);
}

/// Every screen, in the languages whose words are longer than the design's.
void main() {
  final night = DateTime(2026, 12, 24, 3, 12);

  setUpAll(loadFonts);
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  /// As the app really looks today: a direct link, and only what is built.
  ParentStatus parent({int since = 1}) => ParentStatus(
    at: night,
    sinceContact: Duration(seconds: since),
    battery: 82,
    cryWatch: CryWatch.on,
    charging: true,
    network: Network.direct,
    alarmReady: true,
    alarmTestedAt: night.subtract(const Duration(hours: 6)),
    nightLight: true,
    nightLightLevel: .4,
    nightLightFlash: true,
    nightBoost: true,
    boostTooWarm: true,
    cameraWanted: true,
    cameraRunning: true,
    abilities: const {
      ParentAbility.nightLight,
      ParentAbility.switchCamera,
      ParentAbility.nightBoost,
    },
  );

  Map<String, Widget> screens(SampleMonitor controls) {
    final host = FakeHost();
    final services = SampleSetupServices();
    final plan = ValueNotifier(const TestPlan(fault: Fault.kill, quick: true));
    final language = Language(host);
    Widget parentScreen(ParentStatus status) => ParentScreen(
      status: ValueNotifier(status),
      controls: controls,
      picture: const ColoredBox(color: Colors.brown),
      onPhones: () {},
    );
    Widget nursery(NurseryStatus status) => NurseryScreen(
      status: ValueNotifier(status),
      now: () => night,
      onStop: () {},
      onLight: (_) {},
      onCameraOn: null,
      onCameraSide: (_) {},
      onPhones: () {},
      onWifi: () async {},
      onOwnNetwork: () async {},
    );
    return {
      'quiet': parentScreen(parent()),
      'loud': parentScreen(
        parent().copyWith(
          loudSince: () => night.subtract(const Duration(seconds: 13)),
        ),
      ),
      'loud_crying': parentScreen(
        parent().copyWith(loudSince: () => night, cryingSince: () => night),
      ),
      'crying': parentScreen(parent().copyWith(cryingSince: () => night)),
      'cry_off': parentScreen(parent().copyWith(cryWatch: CryWatch.off)),
      'cry_not_working': parentScreen(
        parent().copyWith(cryWatch: CryWatch.notWorking),
      ),
      'checking': parentScreen(parent(since: 11)),
      'lost': parentScreen(
        parent(since: 48).copyWith(charging: false, alarmRinging: true),
      ),
      'checking_offline': parentScreen(
        parent(since: 11).copyWith(offline: true),
      ),
      'lost_offline': parentScreen(
        parent(since: 48).copyWith(alarmRinging: true, offline: true),
      ),
      'camera_stuck': parentScreen(parent().copyWith(cameraStuck: true)),
      'removed': parentScreen(
        parent(since: 48).copyWith(alarmRinging: true, removed: true),
      ),
      'quiet_together': parentScreen(parent().copyWith(listeningPhones: 3)),
      'lost_silenced': parentScreen(
        parent(since: 48).copyWith(alarmRinging: false),
      ),
      'unplugged': parentScreen(
        parent().copyWith(
          charging: false,
          battery: 34,
          unpluggedAt: () => night.subtract(const Duration(hours: 2)),
          batteryLeft: () => const Duration(hours: 2),
        ),
      ),
      'camera_stopped': parentScreen(parent().copyWith(cameraRunning: false)),
      'morning': MorningScreen(night: sampleNight(night), onDone: () {}),
      for (final device in NurseryDevice.values)
        for (final MapEntry(:key, :value) in nurserySamples(
          device,
          night,
        ).entries)
          'nursery_${device.name}_$key': nursery(value),
      'role': RoleScreen(sample: false, onChosen: (_) {}, onTour: () {}),
      for (final role in PhoneRole.values)
        'permissions_${role.name}': PermissionsScreen(
          services: services,
          role: role,
          onDone: () {},
        ),
      'code': CodeScreen(services: services, forNursery: true, onDone: () {}),
      'code_other': CodeScreen(
        services: services,
        forNursery: false,
        onDone: () {},
      ),
      'scan': ScanScreen(
        services: services,
        viewfinder: sampleViewfinder,
        onDone: () {},
      ),
      'type': const TypeScreen(),
      for (final trouble in Trouble.values)
        for (final forCode in [true, false])
          'trouble_${trouble.name}_$forCode': TroubleView(
            desk: services,
            trouble: trouble,
            role: PhoneRole.nursery,
            forCode: forCode,
            onRetry: () {},
          ),
      for (final trouble in [Trouble.noWifi, Trouble.wifiOff])
        for (final forCode in [true, false])
          'own_network_${trouble.name}_$forCode': TroubleView(
            desk: _OwnNetwork(),
            trouble: trouble,
            role: PhoneRole.nursery,
            forCode: forCode,
            onRetry: () {},
            onOwnNetwork: () {},
          ),
      for (final canJoin in [true, false])
        'check_own_network_$canJoin': TonightsCheck(
          services: _OwnNetwork(canJoin: canJoin),
          onStart: () {},
          onPairAgain: () {},
        ),
      'scan_own_network': ScanScreen(
        services: _OwnNetwork(),
        viewfinder: sampleViewfinder,
        onDone: () {},
      ),
      'scan_no_wifi': ScanScreen(
        services: _NoWifi(),
        viewfinder: sampleViewfinder,
        onDone: () {},
      ),
      for (final problem in CheckProblem.values)
        'check_${problem.name}': TonightsCheck(
          services: SampleSetupServices(
            checks: [NightCheck.problem(CheckKind.connection, problem)],
          ),
          onStart: () {},
          onPairAgain: () {},
        ),
      'check': TonightsCheck(services: services, onStart: () {}),
      'test_alarm': TestAlarmScreen(services: services, onClosed: (_) {}),
      for (final role in PhoneRole.values)
        'home_${role.name}': HomeScreen(
          role: role,
          plan: plan,
          language: language,
          onStart: () {},
          onPhones: () {},
          onChangeRole: () {},
          onTour: () {},
          onTools: () {},
        ),
      for (final (name, wanted) in const [('ask', null), ('out', true)])
        'home_version_$name': HomeScreen(
          role: PhoneRole.parent,
          plan: plan,
          language: language,
          onStart: () {},
          onPhones: () {},
          onChangeRole: () {},
          onTour: () {},
          onTools: () {},
          newVersions: _Versions(host, wanted),
          mayLook: () => false,
        ),
      for (final answer in NurseryAnswer.values)
        'family_${answer.name}': FamilyScreen(
          desk: AnsweringDesk(answer),
          onAdd: () {},
          onPairAgain: () {},
        ),
      'tools': TestTools(host: host, plan: plan, beforeDrill: () async {}),
    };
  }

  for (final locale in const [Locale('fr'), Locale('pt')]) {
    for (final (name, size, scale) in [
      ('as designed', designPhone, 1.0),
      ('on a small phone', const Size(320, 568), 1.0),
      ('with large text', designPhone, 2.0),
      ('on a small phone with large text', const Size(320, 568), 2.0),
    ]) {
      testWidgets('$locale fits $name', (tester) async {
        final controls = SampleMonitor();
        final words = lookupAppText(locale);
        for (final MapEntry(key: screen, value: widget) in screens(
          controls,
        ).entries) {
          await showScreen(
            tester,
            widget,
            size: size,
            textScale: scale,
            locale: locale,
          );
          // An overflow is reported as an exception.
          expect(tester.takeException(), isNull, reason: screen);
          expectWholeWords(tester, '$locale $name, $screen');
          for (final button in [words.parentLook, words.nurseryLight]) {
            if (find.text(button).evaluate().isEmpty) continue;
            await tester.ensureVisible(find.text(button));
            await tester.tap(find.text(button));
            await tester.pump(const Duration(seconds: 1));
            expect(tester.takeException(), isNull, reason: '$screen, $button');
          }
          await tester.pumpWidget(const SizedBox());
        }
        await showScreen(
          tester,
          FamilyScreen(desk: AnsweringDesk(NurseryAnswer.given), onAdd: () {}),
          size: size,
          textScale: scale,
          locale: locale,
        );
        await tester.ensureVisible(find.text('Alex’s phone'));
        await tester.tap(find.text('Alex’s phone'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'edit a phone');
        expectWholeWords(tester, '$locale $name, edit a phone');
        await tester.pumpWidget(const SizedBox());
        await showScreen(
          tester,
          TourScreen(firstTime: true, onDone: () {}),
          size: size,
          textScale: scale,
          locale: locale,
        );
        await playTour(tester, words, (moment) async {
          expect(tester.takeException(), isNull, reason: 'tour, $moment');
          expectWholeWords(tester, '$locale $name, tour, $moment');
        });
        await tester.pumpWidget(const SizedBox());
        controls.dispose();
      });
    }
  }
}

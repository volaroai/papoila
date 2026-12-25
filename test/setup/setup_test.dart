import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/setup/check_screen.dart';
import 'package:night_test/setup/code_screen.dart';
import 'package:night_test/setup/family_screen.dart';
import 'package:night_test/setup/flow.dart';
import 'package:night_test/setup/model.dart';
import 'package:night_test/setup/permissions_screen.dart';
import 'package:night_test/setup/role_screen.dart';
import 'package:night_test/setup/sample_services.dart';
import 'package:night_test/setup/scan_screen.dart';
import 'package:night_test/setup/strings.dart';
import 'package:night_test/setup/test_alarm_screen.dart';
import 'package:night_test/setup/type_screen.dart';
import 'package:night_test/trouble.dart';
import 'package:night_test/ui/buttons.dart';

import '../support/family.dart';
import '../support/own_network.dart';
import '../support/screens.dart';

final s = lookupAppText(const Locale('en'));

/// Real as far as the screens know, and steerable from a test.
class FakeServices extends SampleSetupServices {
  final checkResults = StreamController<List<NightCheck>>();
  final scans = StreamController<PairedPhone>.broadcast();
  Object? alarmError;
  Object? removeError;
  Completer<void>? alarmStarts;
  ScanOutcome outcome = const ScanPaired(
    PairedPhone(name: 'Nursery', trust: PairingTrust.sample),
  );
  List<PermissionNeed>? needs;
  Duration codeLife = const Duration(minutes: 10);
  String? wifi = '192.168.1.7';
  Object? codeError;
  @override
  FakeOwnNetwork? ownNetwork;
  Object? settingsError;
  int wifiOpened = 0;
  bool? askedAfterRefusal;
  int codes = 0;
  int alarmStops = 0;
  int redeemed = 0;
  int accepted = 0;

  @override
  bool get isSample => false;

  @override
  Future<List<PermissionNeed>> permissions(PhoneRole role) async =>
      needs ?? await super.permissions(role);

  @override
  Future<PairingCode> createPairingCode() async {
    if (wifi == null) throw const TroubleException(Trouble.noWifi);
    if (codeError case final error?) throw error;
    return PairingCode(
      payload: 'code ${++codes}',
      expiresAt: DateTime.now().add(codeLife),
      trust: PairingTrust.sample,
    );
  }

  @override
  Future<String?> wifiAddress() async => wifi;

  @override
  Future<void> Function()? get openWifi => () async {
    wifiOpened++;
    if (settingsError case final error?) throw error;
  };

  @override
  Future<void> requestPermission(
    PhonePermission permission, {
    bool refused = false,
  }) async {
    askedAfterRefusal = refused;
    await super.requestPermission(permission);
  }

  @override
  Future<void> acceptPhone() async => accepted++;

  @override
  Stream<PairedPhone> watchPairing(PairingCode code) => scans.stream;

  @override
  String? networkIn(String scanned) =>
      scanned.startsWith('DIRECT') ? scanned : null;

  @override
  Future<ScanOutcome> redeemCode(String scanned) async {
    redeemed++;
    return outcome;
  }

  @override
  Stream<List<NightCheck>> watchChecks() => checkResults.stream;

  @override
  Future<void> startTestAlarm() async {
    await alarmStarts?.future;
    if (alarmError case final error?) throw error;
  }

  @override
  Future<void> stopTestAlarm() async => alarmStops++;

  @override
  Future<void> removePhone(String id) async {
    if (removeError case final error?) throw error;
    await super.removePhone(id);
  }
}

const allOk = [
  NightCheck.ok(CheckKind.charger),
  NightCheck.ok(CheckKind.microphone),
  NightCheck.ok(CheckKind.camera),
  NightCheck.ok(CheckKind.connection),
  NightCheck.ok(CheckKind.staysOpen),
  NightCheck.ok(CheckKind.alarm),
];

List<NightCheck> withProblem(CheckKind kind, CheckProblem problem) => [
  ...allOk.where((check) => check.kind != kind),
  NightCheck.problem(kind, problem),
];

bool enabled(WidgetTester tester, String label) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, label)).onPressed !=
    null;

void main() {
  setUpAll(loadFonts);

  group('Tonight’s check', () {
    Future<FakeServices> open(WidgetTester tester) async {
      final services = FakeServices();
      await showScreen(
        tester,
        CheckScreen(services: services, onTestAlarm: () {}, onStart: () {}),
      );
      return services;
    }

    testWidgets('a missing result is never a pass', (tester) async {
      final services = await open(tester);
      services.checkResults.add(allOk.sublist(1));
      await tester.pumpAndSettle();
      expect(find.text(s.setupCheckRunning), findsOneWidget);
      expect(find.text(s.setupCheckReady), findsNothing);
      expect(enabled(tester, s.setupCheckPending), isFalse);
    });

    testWidgets('no charger warns but lets you start', (tester) async {
      final services = await open(tester);
      services.checkResults.add(
        withProblem(CheckKind.charger, CheckProblem.unplugged),
      );
      await tester.pumpAndSettle();
      expect(find.text(s.setupCheckToFix(1)), findsOneWidget);
      expect(enabled(tester, 'Start without the charger'), isTrue);
    });

    for (final (kind, problem) in const [
      (CheckKind.microphone, CheckProblem.microphoneOff),
      (CheckKind.connection, CheckProblem.noContact),
      (CheckKind.alarm, CheckProblem.alarmNotAllowed),
    ]) {
      testWidgets('${problem.name} stops the start', (tester) async {
        final services = await open(tester);
        services.checkResults.add(withProblem(kind, problem));
        await tester.pumpAndSettle();
        expect(enabled(tester, s.setupCannotStart), isFalse);
      });
    }

    testWidgets('old results go when the check breaks', (tester) async {
      final services = await open(tester);
      services.checkResults.add(allOk);
      await tester.pumpAndSettle();
      expect(find.text(s.setupCheckReady), findsOneWidget);
      services.checkResults.addError('gone');
      await tester.pumpAndSettle();
      expect(find.text(s.setupCheckReady), findsNothing);
      expect(enabled(tester, s.setupCannotStart), isFalse);
    });
  });

  group('Without Wi-Fi', () {
    testWidgets('the code screen says so, and the code comes by itself', (
      tester,
    ) async {
      final services = FakeServices()..wifi = null;
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      expect(find.text(s.troubleNoWifiTitle), findsOneWidget);
      expect(find.text(s.troubleHotspotNursery), findsOneWidget);
      expect(find.text(s.setupCodeTitle), findsNothing);
      await expectPicture('code_no_wifi');
      await tester.tap(find.text(s.troubleOpenWifi));
      expect(services.wifiOpened, 1);

      services.wifi = '192.168.1.7';
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(PairingQr), findsOneWidget);
      expect(services.codes, 1);
      await tester.pump(const Duration(seconds: 10));
      expect(services.codes, 1, reason: 'the same Wi-Fi needs no new code');

      // The code would lead to the old place.
      services.wifi = '10.0.0.7';
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(services.codes, 2);
      services.wifi = null;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(PairingQr), findsNothing);
      expect(find.text(s.troubleNoWifiTitle), findsOneWidget);
    });

    testWidgets('the scan screen says so before anyone scans', (tester) async {
      final services = FakeServices()..wifi = null;
      late ValueChanged<String> see;
      await showScreen(
        tester,
        ScanScreen(
          services: services,
          viewfinder: (_, {required onCode, required onRefused}) {
            see = onCode;
            return const SizedBox();
          },
          onDone: () {},
        ),
      );
      expect(find.text(s.troubleNoWifiTitle), findsOneWidget);
      await expectPicture('scan_no_wifi');
      see('code');
      await tester.pump();
      expect(services.redeemed, 0);
      services.wifi = '192.168.1.7';
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(s.troubleNoWifiTitle), findsNothing);
      see('code');
      await tester.pump();
      expect(services.redeemed, 1);
    });

    testWidgets('one tap on the nursery phone does without', (tester) async {
      final services = FakeServices()..wifi = null;
      final network = services.ownNetwork = FakeOwnNetwork(
        onMade: () => services.wifi = '192.168.49.1',
      );
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      await tester.pump();
      expect(find.text(s.withoutWifiNursery), findsOneWidget);
      expect(find.text(s.withoutWifiAsksLocation), findsOneWidget);
      expect(find.text(s.troubleHotspotNursery), findsNothing);
      await expectPicture('code_without_wifi_offer');

      network.trouble = Trouble.wifiOff;
      await tester.tap(find.text(s.withoutWifi));
      await tester.pump();
      await tester.pump();
      expect(find.text(s.troubleWifiOffTitle), findsOneWidget);
      expect(find.text(s.troubleOpenWifi), findsOneWidget);
      network.trouble = null;
      await tester.tap(find.text(s.setupTryAgain));
      await tester.pump();
      await tester.pump();
      expect(network.made, 2);
      expect(find.byType(PairingQr), findsOneWidget);
      expect(find.text(s.withoutWifiRange), findsOneWidget);
      expect(services.codes, 1);
    });

    testWidgets('a phone that cannot make a network is told about hotspots', (
      tester,
    ) async {
      final services = FakeServices()..wifi = null;
      services.ownNetwork = FakeOwnNetwork()..trouble = Trouble.networkFailed;
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      await tester.tap(find.text(s.withoutWifi));
      await tester.pump();
      await tester.pump();
      expect(find.text(s.troubleNetworkFailedTitle), findsOneWidget);
      expect(find.text(s.troubleHotspotNursery), findsOneWidget);
    });

    testWidgets('one scan on the parent phone does without', (tester) async {
      final services = FakeServices()
        ..wifi = null
        ..ownNetwork = FakeOwnNetwork();
      late ValueChanged<String> see;
      await showScreen(
        tester,
        ScanScreen(
          services: services,
          viewfinder: (_, {required onCode, required onRefused}) {
            see = onCode;
            return const SizedBox();
          },
          onDone: () {},
        ),
      );
      expect(find.textContaining(s.withoutWifiScan), findsOneWidget);
      see('DIRECT-ab-Papoila');
      await tester.pump();
      expect(find.text(s.withoutWifiSayYes), findsOneWidget);
      expect(services.redeemed, 0, reason: 'there is time to read it');
      await expectPicture('scan_without_wifi');
      await tester.pump(ScanScreen.readingTime);
      await tester.pump();
      expect(services.redeemed, 1);
      expect(find.text(s.withoutWifiSayYes), findsNothing);
      expect(
        find.text(
          s.scanPairedTitle(
            const PairedPhone(name: 'Nursery', trust: PairingTrust.sample),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('paired phones need no scan', (tester) async {
      final services = FakeServices();
      final network = services.ownNetwork = FakeOwnNetwork(canJoin: true);
      await showScreen(
        tester,
        CheckScreen(services: services, onTestAlarm: () {}, onStart: () {}),
      );
      services.checkResults.add(
        withProblem(CheckKind.connection, CheckProblem.noWifi),
      );
      await tester.pumpAndSettle();
      expect(find.text(s.withoutWifiBothPhones), findsOneWidget);
      await expectPicture('check_without_wifi');
      network.trouble = Trouble.notJoined;
      await tester.ensureVisible(find.text(s.withoutWifi));
      await tester.tap(find.text(s.withoutWifi));
      await tester.pumpAndSettle();
      expect(find.textContaining(s.troubleNotJoinedTitle), findsOneWidget);
      network.trouble = null;
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(s.withoutWifi));
      await tester.tap(find.text(s.withoutWifi));
      await tester.pumpAndSettle();
      expect(network.joined, 2);
      services.checkResults.add(allOk);
      await tester.pumpAndSettle();
      expect(find.text(s.withoutWifiBothPhones), findsNothing);
    });

    testWidgets('settings that do not open are not a dead end', (tester) async {
      final services = FakeServices()
        ..wifi = null
        ..settingsError = 'no such page';
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      await tester.tap(find.text(s.troubleOpenWifi));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(s.setupSettingsFailed), findsOneWidget);
    });
  });

  for (final (error, title) in [
    (const TroubleException(Trouble.capture), s.troubleCaptureTitle),
    (const TroubleException(Trouble.nursery), s.troubleNurseryTitle),
    (StateError('?'), s.troubleUnknownTitle),
  ]) {
    testWidgets('a code that fails says why: $title', (tester) async {
      final services = FakeServices()..codeError = error;
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      expect(find.text(title), findsOneWidget);
      expect(find.text(s.troubleOpenWifi), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      expect(find.text(title), findsOneWidget, reason: 'it is not retried');
      services.codeError = null;
      await tester.tap(find.text(s.setupTryAgain));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PairingQr), findsOneWidget);
    });
  }

  testWidgets('a refused camera leads to the settings', (tester) async {
    final services = FakeServices();
    late VoidCallback refuse;
    await showScreen(
      tester,
      ScanScreen(
        services: services,
        viewfinder: (_, {required onCode, required onRefused}) {
          refuse = onRefused;
          return const SizedBox();
        },
        onDone: () {},
      ),
    );
    refuse();
    await tester.pump();
    await tester.tap(find.text(s.setupPermissionAllowCamera));
    expect(services.askedAfterRefusal, isTrue);
  });

  testWidgets('what was typed is checked before it is tried', (tester) async {
    (String, String)? typed;
    await showScreen(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => typed = await Navigator.of(context).push(
            MaterialPageRoute<(String, String)>(
              builder: (_) => const TypeScreen(),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.setupTypeConnect));
    await tester.pump();
    expect(find.text(s.setupTypeBadAddress), findsOneWidget);
    expect(find.text(s.setupTypeBadCode), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '192,168,1,20');
    await tester.enterText(find.byType(TextField).last, 'abcd efgh jklm npqr');
    await tester.tap(find.text(s.setupTypeConnect));
    await tester.pumpAndSettle();
    expect(typed, ('192.168.1.20', 'abcd efgh jklm npqr'));
  });

  testWidgets('tonight’s check offers the way out', (tester) async {
    final services = FakeServices();
    var again = false;
    await showScreen(
      tester,
      CheckScreen(
        services: services,
        onTestAlarm: () {},
        onStart: () {},
        onPairAgain: () => again = true,
      ),
    );
    services.checkResults.add(
      withProblem(CheckKind.connection, CheckProblem.noWifi),
    );
    await tester.pumpAndSettle();
    expect(enabled(tester, s.setupCannotStart), isFalse);
    await expectPicture('check_no_wifi');
    await tester.tap(find.text(s.troubleOpenWifi));
    expect(services.wifiOpened, 1);
    services.checkResults.add(
      withProblem(CheckKind.connection, CheckProblem.notPaired),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.setupPairAgain));
    expect(again, isTrue);
  });

  group('Test alarm', () {
    testWidgets('asks only once it is sounding', (tester) async {
      final services = FakeServices()..alarmStarts = Completer();
      await showScreen(
        tester,
        TestAlarmScreen(services: services, onClosed: (_) {}),
      );
      expect(find.text(s.setupTestHeard), findsNothing);
      services.alarmStarts!.complete();
      await tester.pumpAndSettle();
      expect(find.text(s.setupTestHeard), findsOneWidget);
    });

    testWidgets('says so when it cannot sound', (tester) async {
      final services = FakeServices()..alarmError = 'refused';
      await showScreen(
        tester,
        TestAlarmScreen(services: services, onClosed: (_) {}),
      );
      expect(find.text(s.setupTestFailed), findsOneWidget);
      expect(find.text(s.setupTestYes), findsNothing);
    });

    testWidgets('an alarm that starts after leaving is stopped', (
      tester,
    ) async {
      final services = FakeServices()..alarmStarts = Completer();
      await showScreen(
        tester,
        TestAlarmScreen(services: services, onClosed: (_) {}),
      );
      await tester.pumpWidget(const SizedBox());
      expect(services.alarmStops, 1);
      services.alarmStarts!.complete();
      await tester.pumpAndSettle();
      expect(services.alarmStops, 2);
    });
  });

  group('Pairing', () {
    testWidgets('a sample pairing is never called paired', (tester) async {
      var done = false;
      await showScreen(
        tester,
        ScanScreen(
          services: SampleSetupServices(),
          viewfinder: sampleViewfinder,
          sampleCode: SampleSetupServices.codePayload,
          onDone: () => done = true,
        ),
      );
      await tester.tap(find.text(s.setupScanSample));
      await tester.pumpAndSettle();
      expect(find.textContaining('Paired with'), findsNothing);
      expect(find.text('Sample code read'), findsOneWidget);
      await tester.tap(find.text('Sample code read'));
      expect(done, isTrue);
    });

    testWidgets('one code seen many times is checked once', (tester) async {
      final services = FakeServices()
        ..outcome = const ScanRejected(ScanRejection.expired);
      late ValueChanged<String> see;
      await showScreen(
        tester,
        ScanScreen(
          services: services,
          viewfinder: (_, {required onCode, required onRefused}) {
            see = onCode;
            return const SizedBox();
          },
          onDone: () {},
        ),
      );
      see('old');
      await tester.pump();
      expect(find.text(s.scanRejected(ScanRejection.expired)), findsOneWidget);
      see('old');
      await tester.pump();
      expect(services.redeemed, 1);
      see('new');
      await tester.pump();
      expect(services.redeemed, 2);
    });

    testWidgets('an expired code is replaced, a used one is not', (
      tester,
    ) async {
      final services = FakeServices()..codeLife = const Duration(minutes: 1);
      await showScreen(
        tester,
        CodeScreen(services: services, forNursery: true, onDone: () {}),
      );
      expect(services.codes, 1);
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      expect(services.codes, 2);
      services.scans.add(
        const PairedPhone(name: 'Pixel', trust: PairingTrust.sample),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Sample code scanned'), findsOneWidget);
      expect(find.byType(PairingQr), findsNothing);
      await tester.pump(const Duration(minutes: 5));
      expect(services.codes, 2);
    });
  });

  testWidgets('only the camera can be skipped', (tester) async {
    final services = FakeServices()
      ..needs = const [
        PermissionNeed(PhonePermission.microphone, PermissionAnswer.refused),
        PermissionNeed(
          PhonePermission.camera,
          PermissionAnswer.notAsked,
          required: false,
        ),
      ];
    var done = false;
    await showScreen(
      tester,
      PermissionsScreen(
        services: services,
        role: PhoneRole.nursery,
        onDone: () => done = true,
      ),
    );
    expect(find.text(s.setupOpenSettings), findsOneWidget);
    expect(find.text(s.setupSkipCamera), findsNothing);
    services.needs = [
      const PermissionNeed(
        PhonePermission.microphone,
        PermissionAnswer.granted,
      ),
      services.needs!.last,
    ];
    await tester.tap(find.text(s.setupOpenSettings));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.setupSkipCamera));
    await tester.pumpAndSettle();
    await tester.tap(find.text(s.setupContinueLabel));
    expect(done, isTrue);
  });

  testWidgets('a phone that could not be removed still shows access', (
    tester,
  ) async {
    final services = FakeServices()..removeError = 'offline';
    await showScreen(tester, FamilyScreen(desk: services, onAdd: () {}));
    Future<void> remove() async {
      await tester.tap(find.text('Alex’s phone'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.setupRemovePhone));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppButton, s.setupRemove));
      await tester.pumpAndSettle();
    }

    await remove();
    expect(find.text('Alex’s phone'), findsOneWidget);
    expect(find.text(s.setupFamilyRemoveFailed), findsOneWidget);
    services.removeError = null;
    await remove();
    expect(find.text('Alex’s phone'), findsNothing);
  });

  testWidgets('a phone gets a new name in one go', (tester) async {
    await showScreen(tester, FamilyScreen(desk: FakeServices(), onAdd: () {}));
    await tester.tap(find.text('Alex’s phone'));
    await tester.pumpAndSettle();
    await expectPicture('family_edit');
    await tester.enterText(find.byType(TextField), ' Grandma ');
    await tester.tap(find.text(s.setupSave));
    await tester.pumpAndSettle();
    expect(find.text('Grandma'), findsOneWidget);
    expect(find.text('Alex’s phone'), findsNothing);
  });

  testWidgets('listening from outside home is turned on and off', (
    tester,
  ) async {
    await showScreen(tester, FamilyScreen(desk: FakeServices(), onAdd: () {}));
    Future<void> open() async {
      await tester.ensureVisible(find.text(s.setupOutside));
      await tester.tap(find.text(s.setupOutside));
      await tester.pumpAndSettle();
    }

    expect(find.text(s.setupOutsideOff), findsOneWidget);
    await open();
    await expectPicture('family_outside');
    expect(find.text(s.setupOutsideTurnOff), findsNothing);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.text(s.setupSave));
    await tester.pumpAndSettle();
    expect(find.text(s.setupOutsideNotALink), findsOneWidget);
    await open();
    await tester.enterText(find.byType(TextField), 'a.example#ABCD');
    await tester.tap(find.text(s.setupSave));
    await tester.pumpAndSettle();
    expect(find.text(s.setupOutsideReady), findsOneWidget);
    await open();
    await tester.tap(find.text(s.setupOutsideTurnOff));
    await tester.pumpAndSettle();
    expect(find.text(s.setupOutsideOff), findsOneWidget);
  });

  testWidgets('nothing can be changed while the nursery phone is silent', (
    tester,
  ) async {
    await showScreen(
      tester,
      FamilyScreen(desk: AnsweringDesk(NurseryAnswer.none), onAdd: () {}),
    );
    expect(enabled(tester, s.setupPairAnother), isFalse);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
  });

  testWidgets('a parent phone shows a code, and lets in who scanned it', (
    tester,
  ) async {
    final services = FakeServices();
    await showScreen(tester, FamilyAccess(desk: services));
    await tester.ensureVisible(find.text(s.setupPairAnother));
    await tester.tap(find.text(s.setupPairAnother));
    await tester.pumpAndSettle();
    expect(find.text(s.setupCodeTitleOtherPhone), findsOneWidget);
    services.scans.add(
      const PairedPhone(name: 'Pixel', trust: PairingTrust.verified),
    );
    await tester.pumpAndSettle();
    expect(services.accepted, 0, reason: 'a person decides');
    await tester.tap(find.text(s.setupDone));
    await tester.pumpAndSettle();
    expect(services.accepted, 1);
    expect(find.text(s.setupFamilyTitle), findsOneWidget);
  });

  testWidgets('both roads lead to the start', (tester) async {
    final started = <PhoneRole>[];
    final services = SampleSetupServices(
      scannedAfter: const Duration(seconds: 1),
    );
    Widget app() => SetupFlow(
      key: UniqueKey(),
      services: services,
      viewfinder: sampleViewfinder,
      sampleCode: SampleSetupServices.codePayload,
      onStart: (_, role) => started.add(role),
    );
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await showScreen(tester, app());
    await tap(s.setupRoleNursery);
    await tap('Allow the microphone');
    await tap('Allow the camera');
    await tap('Allow it to run all night');
    await tap(s.setupContinueLabel);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tap(s.setupStartListening);
    expect(started, [PhoneRole.nursery]);

    await tester.pumpWidget(const SizedBox());
    await showScreen(tester, app());
    await tap(s.setupRoleParent);
    await tap(s.setupScanSample);
    await tap('Sample code read');
    await tap('Allow notifications');
    await tap('Allow alarms');
    await tap(s.setupContinueLabel);
    await tap(s.setupSoundTestAlarm);
    await tap(s.setupTestYes);
    // The sample alarm is silent, so nobody can have heard it.
    expect(find.textContaining('Heard at'), findsNothing);
    await tap('Start without the charger');
    expect(started, [PhoneRole.nursery, PhoneRole.parent]);
  });

  group('Every screen', () {
    final services = SampleSetupServices(now: () => DateTime(2026, 12, 23, 21));
    final screens = <String, Widget>{
      'role': RoleScreen(sample: true, onChosen: (_) {}),
      'permissions': PermissionsScreen(
        services: services,
        role: PhoneRole.nursery,
        onDone: () {},
      ),
      // Runs on real time: a code made at a fixed hour has long expired, and
      // the screen would replace it for ever.
      'code': CodeScreen(
        services: SampleSetupServices(),
        forNursery: true,
        onDone: () {},
      ),
      'scan': ScanScreen(
        services: services,
        viewfinder: sampleViewfinder,
        sampleCode: SampleSetupServices.codePayload,
        onDone: () {},
      ),
      'check': TonightsCheck(services: services, onStart: () {}),
      'test_alarm': TestAlarmScreen(services: services, onClosed: (_) {}),
      for (final answer in NurseryAnswer.values)
        'family_${answer.name}': FamilyScreen(
          desk: AnsweringDesk(answer, now: () => DateTime(2026, 12, 23, 21)),
          now: () => DateTime(2026, 12, 23, 21),
          onAdd: () {},
          onPairAgain: () {},
        ),
    };
    for (final MapEntry(key: name, value: screen) in screens.entries) {
      testWidgets('$name looks right', (tester) async {
        await showScreen(tester, screen);
        await expectPicture(name);
      });
      testWidgets('$name fits a small phone with large text', (tester) async {
        await showScreen(
          tester,
          screen,
          size: const Size(320, 568),
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('scanned looks right', (tester) async {
      await showScreen(tester, screens['scan']!);
      await tester.tap(find.text(s.setupScanSample));
      await tester.pumpAndSettle();
      await expectPicture('scanned');
    });
  });
}

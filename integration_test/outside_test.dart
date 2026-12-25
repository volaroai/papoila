import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:night_test/light.dart';
import 'package:night_test/link.dart';
import 'package:night_test/outside/door.dart';
import 'package:night_test/outside/server_line.dart';
import 'package:night_test/outside/ticket.dart';
import 'package:night_test/pairing/finder.dart';
import 'package:night_test/pairing/noise.dart';
import 'package:night_test/pairing/paired_phones.dart';
import 'package:night_test/pairing/secure_link.dart';
import 'package:night_test/setup/model.dart';

import 'link_test.dart' show RecordingHost;

/// Listens through a server that is already running, as from outside home.
/// `server/README.md` says how to run it, also with nothing but a relay.
const _link = String.fromEnvironment('SERVER_LINK');

/// For pausing the server in the middle of a call.
const _serverPid = int.fromEnvironment('SERVER_PID');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'listens from outside home, and goes on when the server is gone',
    (tester) async {
      await tester.runAsync(() async {
        FlutterSecureStorage.setMockInitialValues({});
        final nurseryHost = RecordingHost(), parentHost = RecordingHost();
        final phones = PairedPhones();
        final parentKey = await NoiseKey.generate();
        final parentId = phoneKeyText(parentKey.public);
        await phones.add(
          PhoneRole.nursery,
          KnownPhone(key: parentId, name: 'Parent'),
        );
        final nurseryKey = await phones.key();
        final names = await FamilyNames.of(nurseryKey);
        final nursery = NurseryLink(
          host: nurseryHost,
          key: nurseryKey,
          knows: phones.knows,
          camera: CameraChoice.off,
          ticketFor: (phone) => names.ticket(phones.server!, phone),
        );
        await nursery.start();
        final door = OutsideDoor(
          host: nurseryHost,
          phones: phones,
          names: names,
          link: nursery,
        );
        await phones.setServer(OutsideServer.parse(_link));
        door.start();

        // At home first, which is where a phone gets its ticket.
        OutsideTicket? ticket;
        final atHome = ParentLink(
          host: parentHost,
          key: parentKey,
          nurseryKey: phoneKeyText(nurseryKey.public),
          places: () => Stream.value('127.0.0.1'),
          onTicket: (it) => ticket = it,
        );
        if (!const bool.fromEnvironment('RELAY_ONLY')) {
          await atHome.start();
          await parentHost.waitForBeats(1);
          await atHome.stop();
          expect(ticket, names.ticket(phones.server!, parentId));
        }
        ticket ??= names.ticket(phones.server!, parentId);
        await Future<void>.delayed(const Duration(seconds: 3));
        expect(door.state, OutsideState.ready);

        final awayHost = RecordingHost();
        final away = ParentLink(
          host: awayHost,
          key: parentKey,
          nurseryKey: phoneKeyText(nurseryKey.public),
          places: () => Stream.value(outsidePlace),
          outside: () => ServerLine.dial(ticket!),
        );
        await away.start();
        await awayHost.waitForBeats(3);
        expect(away.problem, isNull);

        // The call needs the server only to begin.
        if (_serverPid != 0) {
          Process.killPid(_serverPid, ProcessSignal.sigkill);
          await awayHost.waitForBeats(awayHost.beats + 4);
          expect(away.problem, isNull);
        }
        await away.stop();
        door.stop();
        await nursery.stop();
      });
    },
    skip: _link.isEmpty,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

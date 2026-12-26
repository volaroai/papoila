import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papoila/licences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the licences page names what Flutter leaves out', () async {
    registerLicences();
    final entries = await LicenseRegistry.licenses.toList();
    final names = {for (final entry in entries) ...entry.packages};
    expect(
      names,
      containsAll([
        'papoila',
        'Atkinson Hyperlegible Next',
        'YAMNet',
        'ZXing',
        'LiteRT',
        'XNNPACK',
        'Abseil',
        'WebRTC',
        'libvpx',
        'opus',
        'boringssl',
      ]),
    );
    for (final entry in entries) {
      expect(entry.paragraphs, isNotEmpty, reason: '${entry.packages}');
    }
  });

  test('parts with the same text are listed together', () {
    expect(thirdParty('A:\n\nsame\n\n\nB:\n\nsame\n\n\nC:\n\nother\n\nOf:\n\nit\n'), {
      'same': ['A', 'B'],
      'other\n\nOf:\n\nit': ['C'],
    });
    expect(webrtcParts('# opus\n```\n&quot;as is&quot;\n```\n').toList(), [
      ('opus', '"as is"'),
    ]);
  });

  // A newer library can bring other libraries, with licences of their own.
  test('the licence texts are for the versions that are built', () {
    final versions = File('assets/licences/versions.txt').readAsStringSync();
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    String built(String library) =>
        RegExp('"$library:([^"]+)"').firstMatch(gradle)![1]!;
    expect(
      versions,
      'litert ${built('com.google.ai.edge.litert:litert')}\n'
      'webrtc ${built('io.github.webrtc-sdk:android')}\n',
      reason: 'Change the version in tool/licences.sh and run it.',
    );
  });
}

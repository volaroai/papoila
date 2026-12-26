import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Libraries in the app that are under Apache 2.0 and bring no licence file
/// that the build picks up. Keep it in step with THIRD_PARTY.md.
const _underApache = {
  'YAMNet': 'Copyright Google LLC. The model that hears crying, unchanged.',
  'Material icons': 'Copyright Google LLC.',
  'ZXing': 'Copyright ZXing authors.',
  'ZXing Android Embedded': 'Copyright ZXing authors and JourneyApps.',
  'AudioSwitch': 'Copyright Twilio Inc. and David Liu.',
  'ReLinker': 'Copyright KeepSafe Software Inc.',
  'Gson': 'Copyright Google Inc.',
  'Okio': 'Copyright Square, Inc.',
  'JetBrains annotations': 'Copyright JetBrains s.r.o.',
};

/// Adds to the licences page what Flutter doesn't collect by itself: the font,
/// and the native libraries in the Android app. Their licences ask to travel
/// with the app. Call once, before the first screen.
void registerLicences() => LicenseRegistry.addLicense(_licences);

Stream<LicenseEntry> _licences() async* {
  yield _entry([
    'Atkinson Hyperlegible Next',
  ], await rootBundle.loadString('assets/fonts/OFL.txt'));

  // Flutter lists the app's own licence already.
  yield _entry([
    'papoila',
  ], await rootBundle.loadString('LICENSE-APP-STORES.md'));

  final apache = await _text('apache-2.0.txt');
  for (final MapEntry(key: name, value: holder) in _underApache.entries) {
    yield _entry([name], '$holder\n\n$apache');
  }

  yield _entry(['LiteRT'], await _packed('litert.txt.gz'));
  for (final MapEntry(key: text, value: names) in thirdParty(
    await _packed('litert-third-party.txt.gz'),
  ).entries) {
    yield _entry(names, text);
  }

  yield _entry(['WebRTC'], await _text('webrtc-patents.txt'));
  yield _entry(['WebRTC for Android'], await _text('webrtc-android.txt'));
  for (final (name, text) in webrtcParts(await _packed('webrtc.md.gz'))) {
    yield _entry([name == 'webrtc' ? 'WebRTC' : name], text);
  }
}

LicenseEntry _entry(List<String> names, String text) =>
    LicenseEntryWithLineBreaks(names, text);

Future<String> _text(String file) =>
    rootBundle.loadString('assets/licences/$file');

Future<String> _packed(String file) async {
  final data = await rootBundle.load('assets/licences/$file');
  return utf8.decode(
    gzip.decode(Uint8List.sublistView(data)),
    allowMalformed: true,
  );
}

/// Splits LiteRT's list, where each part starts with a line such as `Abseil:`
/// after two empty lines. Lines like it inside a licence have one. Parts with the same text are listed together.
@visibleForTesting
Map<String, List<String>> thirdParty(String notice) {
  final parts = <String, List<String>>{};
  final text = '\n\n\n${notice.replaceAll('\r', '')}';
  final headings = RegExp(r'\n\n\n+([^\n]{1,80}):\n\n').allMatches(text).toList();
  for (var i = 0; i < headings.length; i++) {
    final end = i + 1 < headings.length ? headings[i + 1].start : text.length;
    final body = text.substring(headings[i].end, end).trimRight();
    if (body.isEmpty) continue;
    (parts[body] ??= []).add(headings[i][1]!.trim());
  }
  return parts;
}

/// Splits WebRTC's list, where each part is a `# name` heading and then the
/// text in a fenced block, with a few characters written as in a web page.
@visibleForTesting
Iterable<(String, String)> webrtcParts(String list) sync* {
  for (final part in '\n$list'.split('\n# ').skip(1)) {
    final line = part.indexOf('\n');
    final text = part
        .substring(line + 1)
        .split('\n')
        .where((line) => !line.startsWith('```'))
        .join('\n')
        .replaceAll('&quot;', '"')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&')
        .trim();
    yield (part.substring(0, line).trim(), text);
  }
}

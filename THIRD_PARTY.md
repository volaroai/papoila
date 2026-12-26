# What others made

Papoila's own code is under the [licence of this repository](LICENSE). These
parts keep their own.

## In this repository

| Part | Where | Licence |
| --- | --- | --- |
| Atkinson Hyperlegible Next, a font | `assets/fonts/`, `site/font.woff2` | [SIL Open Font License 1.1](assets/fonts/OFL.txt) |
| YAMNet by Google, the sound model, unchanged | `android/app/src/main/assets/yamnet.tflite` | [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) |
| One Material icon by Google | `android/app/src/main/res/drawable/not_hearing.xml` | [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) |
| Project files made by Flutter's template | `android/`, `ios/` | [BSD 3-Clause](https://github.com/flutter/flutter/blob/master/LICENSE) |

The app's icon, the drawings and the pictures in the tests were made for this
project. There are no sound files: the Android alarm is made in code.

## Brought in when building

`pubspec.lock` lists every Dart and Flutter package. Those, and what they add to
the Android app, are under BSD, MIT or Apache 2.0 terms, which may be combined
with the AGPL. The main ones:

| Part | For | Licence |
| --- | --- | --- |
| [Flutter](https://github.com/flutter/flutter) | The app | BSD 3-Clause |
| [flutter_webrtc](https://github.com/flutter-webrtc/flutter-webrtc) | Sound and picture | MIT |
| [WebRTC](https://webrtc.googlesource.com/src) | Sound and picture | BSD 3-Clause |
| [LiteRT](https://ai.google.dev/edge/litert) | Runs the sound model on Android | Apache 2.0 |
| [cryptography](https://pub.dev/packages/cryptography) | Pairing and encryption | Apache 2.0 |
| [ZXing](https://github.com/zxing/zxing) | Reads the pairing code on Android | Apache 2.0 |

## The licences page in the app

The button "Licences" shows the texts inside the app. Flutter collects those of the
Dart packages and of its own engine. `lib/licences.dart` adds the font, the native
libraries and the sound model, from `assets/licences/`. After changing the version of
LiteRT or WebRTC, change it in `tool/licences.sh` too and run that script.

The server has no dependencies of its own. `workerd` and `wrangler`, which run
and deploy it, are separate programs.

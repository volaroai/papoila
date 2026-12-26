# Papoila

A baby monitor made from two phones: one by the cot, one with you. Papoila is
Portuguese for poppy, said *pah-POY-lah*.

> [!WARNING]
> **This is an early test version. Do not rely on it to watch a child.** Keep
> using the baby monitor you trust. It is not a medical device, and it does not
> check breathing or health.

## Where it stands

- **Android only for now.** There is iPhone code, but it is behind and has not
  been tried on an iPhone.
- **No full night has been completed and checked yet.** The alarm for a dead app
  has worked on one real phone, in a 2-minute drill.
- **Nobody independent has reviewed the security.** See [SECURITY.md](SECURITY.md).
- There is nothing to download yet. You build it yourself.
- Most of the code was written with Claude, an AI model.

## What it does

The nursery phone sends sound to the parent phone, and the picture when you look.
At home it goes straight over your Wi-Fi, encrypted, without internet, an account
or a server.

It is built around one question: if something dies at 4 a.m., does your phone
still ring? Every 5 seconds the nursery phone sends a heartbeat. It counts only
if the microphone hears something and sound is really arriving.

| When contact is lost | What rings |
| --- | --- |
| After 45 seconds | The app, if it is still running |
| 2 to 3 minutes after the last heartbeat | A backup alarm held by the phone's own system, which needs no running app |

There is also:

- pairing once by QR code, and up to four parent phones listening
- a soft light in the nursery and a brighter picture in the dark, from your phone
- a label when the room [sounds like crying](docs/cry-detection.md), worked out on
  the nursery phone. It misses some, and no alarm depends on it
- [use without any Wi-Fi around](docs/without-wifi.md), where the nursery phone
  makes a small network of its own (Android only)
- [listening from outside home](docs/outside-home.md), through a small server that
  you run yourself. It has not been tried on a mobile network yet
- English, French and Portuguese

## Try it

You need Flutter 3.50.4 and an Android 16 phone. An older Android phone can be the
nursery phone, with a test build. [docs/overnight-test.md](docs/overnight-test.md)
has the setup, the failures to try on purpose, and how to read the result.

## Develop

```sh
flutter run --release            # on a connected phone
flutter test                     # logic and screens
flutter test integration_test/link_test.dart    # both ends of the real link on one device
flutter run -t lib/parent/preview.dart    # parent screens with a pretend night
dart run tool/report.dart parent.jsonl nursery.jsonl
```

| Path | Holds |
| --- | --- |
| `lib/app.dart` | Which screen comes next, and what starts and stops on the way |
| `lib/link.dart` | Connection, heartbeats, and what counts as a good one |
| `lib/pairing/` | Keys, handshakes and who may listen. [How it works](docs/pairing.md) |
| `lib/night/` | Joins the screens to the link, the alarms and what the phone allows |
| `lib/parent/`, `lib/nursery/`, `lib/setup/` | The screens |
| `lib/ui/` | Colours, type and the state language every screen shares |
| `lib/tour/` | A pretend night to play with. It must never reach the microphone, the camera, the link or the alarm |
| `lib/outside/`, `server/` | Listening from outside home |
| `lib/licences.dart` | What the licences page shows beyond what Flutter collects |
| `lib/new_version.dart` | The notice about a new version, only in the copy people download directly |
| `lib/host.dart` | What Kotlin and Swift must provide |
| `lib/l10n/` | Every word the screens show |
| `lib/tools/`, `lib/report.dart` | Faults on purpose, the night log, and its report |
| `android/.../night_test/` | Background service, alarms, and the backup alarm in its own process |
| `ios/Runner/` | The same for iPhone |
| `site/` | The website |

[docs/video.md](docs/video.md) explains the picture, and
[docs/release.md](docs/release.md) how a version is signed and published. GitHub builds and signs
each version once that is approved, and publishes none by itself.

## Help

Running a night on your own phones is the most useful thing you can do.
[CONTRIBUTING.md](CONTRIBUTING.md) says how, who decides, and what every change
must respect.

## Licence

[AGPL-3.0](LICENSE), with a [permission for app stores](LICENSE-APP-STORES.md).
You may use, change and share it. If you pass on a changed version, or let others
use one over a network, you must offer them its source under the same terms.
[THIRD_PARTY.md](THIRD_PARTY.md) lists what others made.

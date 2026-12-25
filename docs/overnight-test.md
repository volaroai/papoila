# Overnight test

Use two phones on the same Wi-Fi, both charging. They need iOS 26 or Android 16,
or later. Keep using whatever you rely on today to watch your child.

Any pairing works. The parent phone is the one being tested, so swap roles to
test the other.

| Phones | What it tests |
| --- | --- |
| iPhone and Android | Swap roles between nights to test both alarms |
| Two iPhones | The iPhone backup alarm, and a nursery iPhone kept open all night |
| Two Androids | The Android backup alarm, and a nursery phone with its screen off |

## Install

Build from a computer with Flutter 3.50.4 and the phone connected.

**Android:** run `flutter run --release`. Without a computer, start the
[Android workflow](../../../actions/workflows/android.yml) by hand and install
the APK it makes. A run costs about 10 GitHub Actions minutes.

An older Android phone can still be the nursery phone. Build it a test version
with `flutter build apk --release --target-platform android-arm64 --split-per-abi
-P testMinSdk=29`. It pairs with the normal version, but says nothing about how
the backup alarm behaves on Android 16. On a Huawei, open **Settings > Apps > App
launch**, turn off automatic management for Papoila, and allow all three
options, or the phone may close it overnight.

**iPhone:** on a Mac with Xcode 26, open `ios/Runner.xcworkspace` once, choose
your team under Signing, then run `flutter run --release`. A free Apple account
works, but the app stops opening after 7 days. Do not hide the app or lock it
behind Face ID: iOS then drops its alarms without saying so.

## Quick check, 10 minutes

1. On the spare phone, choose **In the nursery**. Allow the microphone, the
   camera and running all night. It then shows a code.
2. On your phone, choose **With me** and point it at that code. If the camera
   can't read it, tap **Type it instead** and enter the address and the code
   shown under it.
   This is needed once. On later evenings, open the app on both phones and
   start.
3. Fix what **Tonight’s check** asks for. Tap **Sound the test alarm** and see if
   it is loud enough. Tap **Start listening** and wait for the pink circle.
4. Tap **Look** and check the picture. Try **Switch camera** and the light, on
   either phone. The sound should not stop. With the picture open, lock your
   phone for a minute. The sound should carry on, and the picture should be back
   by itself when you unlock.
5. Hold **Hold to stop**. Tap **Test tools**, turn on **Quick timings**, and
   start again. Lock your phone, then put the nursery phone in airplane mode.
   Your phone should ring within about 25 seconds.
6. Stop, open **Test tools** again, choose **Kill app** in 2 minutes with
   **Quick timings** on, start and lock the phone. It should ring within a minute
   of the app dying.

What you choose in **Test tools** counts for the next start only. The start
screen says what is planned, so a forgotten test can't spoil a real night.

## Without any Wi-Fi

This needs two Android phones and version 0.9.0 on both. Leave Wi-Fi switched on,
but make both phones forget or leave the Wi-Fi around them. Leave mobile data on.

1. Open both apps on your usual Wi-Fi once and wait for the pink circle. Stop,
   and leave the Wi-Fi.
2. Tap **Start listening** on the nursery phone, then **Use without Wi-Fi**. Do
   the same on your phone and say yes when it asks to connect. Wait for the pink
   circle, and check the sound and the picture.
3. Walk to the furthest place you would be. Then walk out of reach: your phone
   should ring within a minute. Come back: it should listen again by itself.
4. Let it run a night with both screens off and both phones charging. On the next
   evening, start both and note whether your phone asks anything.

See [without-wifi.md](without-wifi.md) for how it works.

## Language

The app follows the phone: English, French or Portuguese, and English for any
other. **Language**, at the bottom of the start screen, changes it for the app,
its notifications and its alarms. The report stays in English.

## Lock screen and alarm

While it runs, the lock screen says whether the nursery is heard, whether it is
loud, and when contact was lost. It moves on by itself: 10 seconds without
contact says **Checking**, even if the app is frozen. It has no Stop, because one
touch in the dark must not end the night. Some phones hide notifications on the
lock screen until you allow them in the phone's settings.

If the app is dead, the backup alarm opens a yellow screen of its own. The sound
does not depend on that screen: it runs apart, and goes on if the screen fails.

## Camera and light

The nursery phone starts with its rear camera and remembers the last one used.
The light is off until you turn it on. The flash works with either camera, and
on a night with sound alone. It dims only if the phone supports it: from Android
15 with the rear camera, from Android 13 otherwise. Some phones may refuse the
flash while the front camera films; the app then says that the light did not
change. With the front camera you can choose the screen instead, in white, warm
or red, and the app must stay open on that phone.

To see more without any light, tap **Brighten picture** under **Look**. See
[video.md](video.md).

The light goes off by itself when the battery reaches 42 °C, when the phone says
it is slowing down from heat, or at 20% battery off the charger. It stays off
until you turn it on again. Keep it off for the first night: that night is the
baseline.

## A real night

Start without **Quick timings**. Keep both phones in the same room when you test a
dead parent app: a dead iPhone app cannot record that its alarm rang, so the
nursery phone's microphone is the witness.

Try one failure a night. The timed ones need nobody awake.

| Failure | How |
| --- | --- |
| None, the baseline | Let it run for 8 hours or more |
| Parent app dies at 4 a.m. | Kill app, timed, on the parent phone |
| Parent app freezes | Freeze app, timed, on the parent phone |
| Nursery app dies | Kill app, timed, on the nursery phone |
| Wi-Fi goes | Router on a timer plug |
| A phone call comes in | Call the parent phone |
| Alarm on its own, iPhone | Turn off **Notification with the backup alarm** in **Test tools** |
| One phone only | **Alarm drill with this phone only**, with a timed kill |

Repeat the 4 a.m. kill on iPhone most of all. Developers report that iPhone
system alarms sometimes arrive minutes late when the phone has been
[idle and locked](https://developer.apple.com/forums/thread/846063). The backup
alarm depends on them.

## Two parents

This needs three phones: one in the nursery and two with you. On the parent phone
that is already paired, open **Paired phones**, tap **Add another phone**, and
scan the code with the new one.

1. Start listening on both. Each should show the circle, and **2 listening**.
2. Hold **Hold to stop** on one. The other must carry on without a gap or an
   alarm.
3. Start it again, then put it in airplane mode. Only that phone should ring.
   Silence it. The other must still show **Listening**.
4. Tap **Look** on both. Both should see the picture, less sharp than alone. Leave
   it for 15 minutes. The nursery phone's night log has its battery temperature as
   `tempC`. This step is about an old phone getting too warm.
5. Tap **2 listening** on one phone and remove the other. It should lose sound at
   once, and ring within a minute.

With two phones, check that **Look** still shows a picture and that it comes back
after you close it, because the way it is sent has changed. Then tap **Who
listens**, rename your phone, and go back. The night should still be running.

## In the morning

Open **Test tools** on the parent phone and tap **Report**. For the full answer, tap **Share** on both
phones and run:

```sh
dart run tool/report.dart parent.jsonl nursery.jsonl
```

`NO ALARM RECORDED` is a failed night. Keep both logs.

## Known gaps

- Android's **Force stop** button, and swiping the app away on some brands,
  removes the backup alarm too. Nothing on the phone can ring after that.
- The nursery iPhone must stay open on screen. iOS stops the camera otherwise.
- If the nursery phone gets a new address overnight, the parent phone looks for
  it again. If that takes longer than 45 seconds, the alarm rings.
- The pairing has been reviewed by its author, not by an outsider. See
  [pairing.md](pairing.md).
- Four parent phones at most can listen at once. So far that has been tried only
  on one computer, never with three real phones.
- On iPhone the lock screen says nothing about the room yet. That needs a Live
  Activity.

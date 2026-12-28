# The Google Play listing

What to type into Play Console. [release.md](release.md#google-play) says how to
upload the app and which key to give Google. Checked against Google's rules and
this code on 28 December 2026. Both change, so check again after a while.

## Decide first

These appear publicly, and only the owner of the account can choose them.

| | What Google shows |
| --- | --- |
| The account | A personal account shows its legal name, country and developer email [to everybody](https://support.google.com/googleplay/android-developer/answer/13628312) |
| Contact email | The store page needs one. Use an address made for Papoila, not a private one. The privacy policy sends people to it |
| [Trader or not](https://support.google.com/googleplay/android-developer/answer/17594752) | A trader also shows an address and a phone number. A personal hobby is unlikely to count. Work for a business can, even when the app costs nothing. A false "non-trader" can get the app removed |

## Store listing

The words and pictures are in `fastlane/metadata/android/`, one folder per
language, in the layout that [fastlane supply](https://docs.fastlane.tools/actions/supply/)
reads. [Home Assistant](https://github.com/home-assistant/android/tree/main/fastlane/metadata/android/en-US),
[Immich](https://github.com/immich-app/immich/tree/main/mobile/android/fastlane/metadata/android/en-US)
and [Wikipedia](https://github.com/wikimedia/apps-android-wikipedia/tree/main/fastlane/metadata/android)
keep theirs the same way. Nothing here uploads them.

| Play Console field | File |
| --- | --- |
| App name | `title.txt` |
| Short description | `short_description.txt` |
| Full description | `full_description.txt` |
| App icon, 512 × 512 | `images/icon.png` |
| Feature graphic, 1024 × 500 | `images/featureGraphic.png` |
| Phone screenshots, 1080 × 1920 | `images/phoneScreenshots/`, in the order of their numbers |

Default language `en-US`, then add `pt-PT` and `fr-FR`. Category: **Parenting**.
Website: `https://papoila.volaro.ai`. Privacy policy:
`https://papoila.volaro.ai/privacy/`.

The screenshots are drawn from the app's own screens. Draw them again after a
screen changes:

```sh
flutter test tool/store_pictures_test.dart --update-goldens   # on Linux
node tool/store_art.js                                        # needs Playwright and Pillow
```

## App content

| Question | Answer |
| --- | --- |
| Privacy policy | `https://papoila.volaro.ai/privacy/` |
| Ads | No |
| Advertising ID | No |
| App access | All functionality is available without special access. Add the note below |
| Target audience | 18 and over. The app is for parents, not for children |
| News app | No |
| Government app | No |
| Financial features | None |
| Health | No health features. It checks no breathing or health. A medical app would also need a company account |
| Content rating | Category "All other app types". No violence, sex, language, drugs or gambling. No purchases. No sharing of location. Under users who interact or share content, say yes if the question includes sound and picture between a family's own paired phones |

The note for reviewers, under App access:

```text
Papoila needs two phones. On the first, choose "In the nursery"; on the second,
choose "With me" and scan the code. Both must be on the same Wi-Fi. There is no
account and no login. With one phone, use "Take the tour": it plays a whole
night, and nothing in it uses the microphone, camera or alarm.
```

## Data safety

**Does your app collect or share any of the required user data types? No.**

This ends the form. Google counts data as collected when it
[leaves the phone for somebody who can read it](https://support.google.com/googleplay/android-developer/answer/10787469):

- Sound and picture go between the family's own phones, encrypted from end to end.
- A server for listening from outside home is run by the family, not by us.
- The night log leaves only when somebody taps "Share" and picks where to.
- The Google Play build looks for no new versions (it has no `CHANNEL=direct`).
- There are no analytics, ads or crash reporting in the app.

Answer again if any of this changes.

## Permission declarations

Play Console asks after the first upload. Each foreground service type needs a
few words, what goes wrong if it is stopped, and a
[link to a video](https://support.google.com/googleplay/android-developer/answer/13392821)
that shows somebody starting it.

| Type | What it does | If Android stops it |
| --- | --- | --- |
| Microphone | The nursery phone listens to the room, with the screen off, after a parent taps "Start listening" | The parents no longer hear the baby |
| Camera | The nursery phone shows the cot when a parent taps "Look" | The parents can't see the cot |
| Media playback | The parent phone plays the sound of the room with its screen off | The parents no longer hear the baby |
| System exempted | Sounds the backup alarm when contact is lost, even if the app has stopped. The app holds `USE_EXACT_ALARM` | Nobody is woken |

The minimum is Android 10. Up to Android 12 the app uses `SCHEDULE_EXACT_ALARM`
instead (`maxSdkVersion` 32), for the same backup alarm. If Play Console asks
about it, give the same answer as for the exact alarm below.

**Full-screen intent:** yes, the app's core function includes an alarm. It rings
and fills the screen when the parent phone loses contact with the nursery.

**Exact alarm:** an alarm app. The backup alarm is set for a few minutes after
the last heartbeat and moved on by each new one.

**Videos to record**, on two real phones, unlisted on YouTube, showing no faces or
names:

1. Nursery phone: choose "In the nursery", allow the microphone and camera, tap
   "Start listening", turn the screen off.
2. Parent phone: tap "Start listening", turn the screen off with the sound still
   playing, then open the app and tap "Look".
3. Switch off the nursery phone and wait until the parent phone rings.

## What Google could refuse

My reading of the rules, not Google's answer.

| Risk | Why | If it happens |
| --- | --- | --- |
| **Highest:** `USE_EXACT_ALARM` | Google [keeps it for alarm, timer and calendar apps](https://support.google.com/googleplay/android-developer/answer/16558241). A baby monitor with an alarm is our argument | Use `SCHEDULE_EXACT_ALARM`, which the parent allows in the settings. Needs code |
| Full-screen alarm | Allowed without asking only for [alarm and calling apps](https://support.google.com/googleplay/android-developer/answer/13392821) | The app already asks for the permission in setup |
| Seen as a monitoring app | [Such apps](https://support.google.com/googleplay/android-developer/answer/9888380) must say so in a manifest flag. This one watches a room with the family's own phone, shows a notification and says what it sends | Add `isMonitoringTool` = `child_monitoring` to the manifest |
| Low: run all night | Asking to skip battery limits is limited. [Safety apps for families](https://developer.android.com/training/monitoring-device-state/doze-standby) are named as acceptable | Say that monitoring stops without it |
| Reviewer can't try it | It needs two phones | Point to the note and the tour, and send a video |

## Before pressing publish

- The privacy policy page is live, and the build holds its address (Licences).
- The key is handed to Play **before** the first upload, testing included
  ([release.md](release.md#google-play)).
- A personal account made after 13 November 2023 first needs
  [12 testers for 14 days](https://support.google.com/googleplay/android-developer/answer/14151465).
- The warning that this is a test version stays in the listing until it is no
  longer true.

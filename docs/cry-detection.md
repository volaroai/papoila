# Cry detection

The nursery phone says when the room sounds like crying. It is a label and
nothing more: loud alerts and lost-contact alarms are decided without it, so a
cry that it misses is still a loud sound. It says nothing about why a baby
cries, and it is not a medical device.

## How it works

It runs on the nursery phone, beside the sound link. No sound is stored or sent
for it, and it needs no internet and no Google services. The nursery phone is
the right place because it has the sound before it is compressed for sending and
before any is lost on the way, and it stays on its charger.

1. Sound is cut into windows of 0.975 seconds that overlap by half.
2. A window below -60 dB is skipped. In a quiet room the model never runs.
3. A window below -30 dB is made louder, up to -30 dB.
4. The model scores it. The score is the higher of its "Crying, sobbing" and
   "Baby cry, infant cry" classes.
5. A heartbeat, every 5 seconds, says "crying" if two windows since the last one
   scored 0.3 or more.
6. The parent phone ends the crying after three heartbeats without it.

If the model cannot run, the button on the listening screen says "not working"
and everything else goes on. If the model crashes the app twice while it loads,
that version of the app does not load it again on that phone.

## Models and licences

| Phone | Model | Licence |
| --- | --- | --- |
| Android | [YAMNet](https://github.com/tensorflow/models/tree/master/research/audioset/yamnet) by Google, 4 MB, `android/app/src/main/assets/yamnet.tflite` | Apache 2.0, as written inside the file |
| Android | [LiteRT](https://ai.google.dev/edge/litert) 2.5.0, which runs it | Apache 2.0 |
| iPhone | The sound classifier in iOS | Part of iOS |

Apache 2.0 code may be used in an AGPL-3.0 app. The model file is unchanged, from
`storage.googleapis.com/mediapipe-models/audio_classifier/yamnet/float32/latest/yamnet.tflite`,
SHA-256 `4d8b4a53282dc83ef04e3e7dbc4fbc98082e34e44ed798e16c3a0cdd4c584faf`.

## How well it works

Measured on 2026-12-23 on a computer, with the Android model and the rule above.
**Not yet measured with a phone's microphone in a real nursery.** The level of
0.3 was chosen on these same recordings, so expect somewhat worse at home.

On 2026-12-26 the app's own windows, model and rule ran on an Android 16
emulator with LiteRT 1.4.2 and with 2.5.0: 160 ESC-50 clips, each also 40 dB
quieter, gave the same score to two decimals on both. To check again, run the
Android workflow by hand with the drills ticked.

### Crying it found

| Recordings | Found |
| --- | --- |
| [ESC-50](https://github.com/karolpiczak/ESC-50), 40 clips of crying, 5 seconds each | 37 of 40 |
| [Donate-a-cry](https://github.com/gveres/donateacry-corpus), 457 clips recorded by parents on phones | 338 (74%) |

The second set is unchecked, and the model hears mostly speech or silence in many
of the clips it missed. Nobody has listened to them to say how many hold no
crying, so 74% is what was measured, and not a corrected number.

What makes it miss, using the 40 clips from ESC-50:

| Condition | Found of 40 |
| --- | --- |
| Crying at -35 dB | 37 |
| Faint, at -45 dB | 36 |
| Very faint, at -55 dB | 30 (14 without step 3) |
| Barely there, at -65 dB | 14 |
| White noise, 20 dB below the crying | 30 |
| White noise, 10 dB below | 17 |
| White noise, 5 dB below | 4 |
| White noise as loud as the crying | 0 |
| Television, 10 dB below | 27 |
| Television as loud as the crying | 11 |

**A white noise machine close to the nursery phone hides crying from it.** Keep
the machine away from the phone. A fan has not been tried.

### Other sounds it called crying

| Recordings | Wrongly labelled |
| --- | --- |
| Cats, ESC-50 | 2 of 40 clips |
| Creaking doors, ESC-50 | 2 of 40 |
| Breathing, ESC-50 | 1 of 40 |
| The other 46 kinds of sound in ESC-50, among them laughing, dogs, coughing, snoring, sirens and vacuum cleaners | 0 of 1,840 |
| Television in a real room, 55 minutes, 4 microphones ([VOiCES](https://iqtlabs.github.io/voices/)) | 0 |
| Music in the same room, 55 minutes, 4 microphones | 0 |
| The same room with nothing playing, 55 minutes, 4 microphones | 0 |
| White and pink noise, 5 minutes each | 0 |

Not tried: other children crying or shouting nearby, a crying baby on television,
toys. A second baby in earshot will be called crying, because it is.

The iPhone classifier has not been measured at all, and its level of 0.5 is a
guess. The iPhone code has not been compiled.

None of these recordings are in this repository. ESC-50 is for non-commercial
use, and was only used to measure.

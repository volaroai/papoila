#!/usr/bin/env bash
# Checks on an emulator that the crying label works: what the app makes of
# recorded clips, then that the release build loads and runs the model.
# Usage: android_cry_drill.sh app-release.apk, after fetch_cry_clips.sh.
set -euo pipefail
apk=$1
app=ai.volaro.papoila
code=app.babymonitor.night_test
log=/data/user_de/0/$app/files/night-log.jsonl
sdk=$ANDROID_HOME
export ANDROID_AVD_HOME=$(mktemp -d)
image=${IMAGE:-"system-images;android-36;google_apis;x86_64"}
export PATH=$sdk/cmdline-tools/latest/bin:$sdk/platform-tools:$sdk/emulator:$PATH

sdkmanager --install emulator platform-tools "$image" >/dev/null < <(yes)
echo no | avdmanager create avd --force -n cry -k "$image" -d pixel_6
emulator -avd cry -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect ${EMULATOR_ARGS:-} &
trap 'status=$?; ((status == 0)) || adb logcat -d | grep -iE "night_test|papoila|AndroidRuntime|litert|tflite|CryClips" || true; adb emu kill || true' EXIT
timeout "${BOOT_TIMEOUT:-300}" adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'

adb logcat -c
(cd android && ./gradlew :app:connectedDebugAndroidTest)
adb logcat -d -s CryClips:I

# The app above is a debug build with its own key.
adb uninstall $app || true
adb logcat -c
adb install -r "$apk"
adb shell pm grant $app android.permission.RECORD_AUDIO
adb shell am start -W -n $app/$code.MainActivity
sleep 40
# A release app keeps its files to itself, so read them as root.
adb root
adb wait-for-device
adb shell cat $log | tee night-log.jsonl
grep -q '"e":"cry_started"' night-log.jsonl
if grep -q '"e":"cry_error"' night-log.jsonl; then exit 1; fi
grep '"e":"cry_beat"' night-log.jsonl | grep -qE '"score":[0-9]'

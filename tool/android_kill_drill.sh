#!/usr/bin/env bash
# Kills the parent app while the emulator is locked and in Doze, then checks
# that Android itself still rings. Usage: android_kill_drill.sh app-debug.apk
set -euo pipefail
apk=$1
app=ai.volaro.papoila
code=app.babymonitor.night_test
log=/data/user_de/0/$app/files/night-log.jsonl
sdk=$ANDROID_HOME
# avdmanager and the emulator otherwise disagree about where devices live.
export ANDROID_AVD_HOME=$(mktemp -d)
image=${IMAGE:-"system-images;android-36;google_apis;x86_64"}
export PATH=$sdk/cmdline-tools/latest/bin:$sdk/platform-tools:$sdk/emulator:$PATH

sdkmanager --install emulator platform-tools "$image" >/dev/null < <(yes)
echo no | avdmanager create avd --force -n drill -k "$image" -d pixel_6
emulator -avd drill -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect ${EMULATOR_ARGS:-} &
trap 'status=$?; ((status == 0)) || adb logcat -d | grep -iE "night_test|papoila|AndroidRuntime|AlarmManager" || true; adb emu kill || true' EXIT
timeout "${BOOT_TIMEOUT:-300}" adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'

adb install -r "$apk"
adb shell pm grant $app android.permission.POST_NOTIFICATIONS || true # New in Android 13.
adb shell am start -W -n $app/$code.MainActivity
sleep 15
adb shell input keyevent KEYCODE_SLEEP
adb shell dumpsys battery unplug
adb shell dumpsys deviceidle force-idle
adb logcat -c
# Killed 40 s after launch. The backup alarm is due at most 60 s after that.
for _ in $(seq 30); do
  sleep 5
  adb shell run-as $app cat $log > night-log.jsonl
  if grep -q '"e":"ringing"' night-log.jsonl; then break; fi
done
cat night-log.jsonl

echo "Ringing service:"
adb shell dumpsys activity services $app/$code.AlarmService | grep -E "isForeground|ServiceRecord"
adb shell dumpsys audio | grep -E "started.*USAGE_ALARM"
grep -q '"e":"fault"' night-log.jsonl
grep -q '"e":"deadman_fired"' night-log.jsonl
# The alarm's own screen must open over the locked phone, without delay.
echo "Alarm screen:"
for try in 1 2 3; do
  screen=$(adb shell dumpsys activity activities | grep AlarmActivity || true)
  [[ -z $screen ]] || break
  sleep 1
done
head -3 <<<"$screen"
[[ -n $screen ]]
# The restart handler can ring too, and that would prove nothing here.
if grep -q '"e":"monitoring_lost"' night-log.jsonl; then exit 1; fi
dart run tool/report.dart night-log.jsonl | tee report.txt
grep -q "backup alarm after" report.txt

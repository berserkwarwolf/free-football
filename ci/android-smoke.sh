#!/usr/bin/env bash
# Boot a blank emulator, install the actual APK, launch offline, and verify
# that the game remains foregrounded and has no script or process crash.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
: "${sdk:?Set Android SDK path}"
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
pkg=com.berserkwarwolf.freefootball
mkdir -p build
avd_name="freefootball_api35_${GITHUB_RUN_ID:-$$}_${GITHUB_RUN_ATTEMPT:-1}"
export ANDROID_SERIAL=emulator-5556
if adb devices | grep -q '^emulator-5556[[:space:]]'; then
  echo "Refusing to overwrite or operate another emulator on port 5556" >&2
  exit 1
fi
echo no | avdmanager create avd --name "$avd_name" --package 'system-images;android-35;google_apis;x86_64' --device pixel_6
emulator -avd "$avd_name" -port 5556 -no-window -no-audio -no-boot-anim -no-snapshot \
  -gpu swiftshader -accel on -memory 4096 -camera-front none -camera-back none \
  > build/emulator.log 2>&1 &
emulator_pid=$!
cleanup() {
  adb logcat -d > build/android-logcat.txt || true
  adb exec-out screencap -p > build/android-screen.png || true
  adb emu kill || true
  kill "$emulator_pid" 2>/dev/null || true
}
trap cleanup EXIT
timeout 240 adb wait-for-device
timeout 240 bash -c 'while [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d "\r")" != 1 ]]; do sleep 3; done'
adb shell input keyevent 82
adb shell wm size 720x1280
adb shell wm density 240
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell svc wifi disable
adb shell svc data disable
adb install -r build/Free-Football.apk
adb logcat -c
activity="$(adb shell cmd package resolve-activity --brief "$pkg" | tr -d '\r' | tail -1)"
[[ "$activity" == "$pkg/"* ]] || { echo "Missing launcher activity: $activity" >&2; exit 1; }
timeout 90 adb shell am start -W -n "$activity"
sleep 12
pid="$(adb shell pidof "$pkg" | tr -d '\r')"
[[ -n "$pid" ]] || { echo "App exited after launch" >&2; exit 1; }
# Read the real rendered dimensions; Android wm size often returns portrait
# even when the active display is rotated for a landscape game.
adb exec-out screencap -p > build/android-menu.png
read -r width height < <(python3 -c 'import struct; f=open("build/android-menu.png","rb"); f.seek(16); print(*struct.unpack(">II", f.read(8)))')
(( width > height )) || { echo "Expected landscape activity, got ${width}x${height}" >&2; exit 1; }
adb shell input tap "$((width/2))" "$((height*68/100))"
sleep 4
adb logcat -d --pid "$pid" | grep 'FF_MATCH_STARTED' || { echo "Play button did not start the match" >&2; exit 1; }
# Mark a forward pass/shot at kickoff; try a short follow-up tap if the first
# gesture went through a transient UI boundary.
adb shell input swipe "$((width/2))" "$((height*72/100))" "$((width*55/100))" "$((height*36/100))" 450
sleep 3
adb logcat -d --pid "$pid" > build/android-game-log.txt
if ! grep -q 'FF_STRIKE' build/android-game-log.txt; then
  adb shell input tap "$((width*53/100))" "$((height*35/100))"
  sleep 4
fi
pid_after="$(adb shell pidof "$pkg" | tr -d '\r')"
[[ "$pid_after" == "$pid" ]] || { echo "Game crashed or restarted after touch input" >&2; exit 1; }
adb logcat -d --pid "$pid" > build/android-game-log.txt
grep 'FF_STRIKE' build/android-game-log.txt || { echo "No in-game strike confirmed" >&2; exit 1; }
if grep -E 'SCRIPT ERROR:|Parse Error:|FATAL EXCEPTION|Fatal signal' build/android-game-log.txt; then
  echo "Fatal errors detected in app log" >&2
  exit 1
fi
adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | grep -F "$pkg"
echo "PASS: APK installed, launched offline, started a match, performed a strike and remained running."

#!/usr/bin/env bash
# Boot a blank emulator, install the actual APK, launch offline, and verify
# that the game remains foregrounded and has no script or process crash.
set -Eeuo pipefail
stage="setup"
cd "$(dirname "$0")/.."
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
: "${sdk:?Set Android SDK path}"
export PATH="$sdk/platform-tools:$sdk/emulator:$sdk/cmdline-tools/latest/bin:$PATH"
pkg=com.berserkwarwolf.freefootball
mkdir -p build
avd_name="ff35_${GITHUB_RUN_ID:-$$}_${GITHUB_RUN_ATTEMPT:-1}"
serial=emulator-5556

# avdmanager and emulator can use different fallback homes on CI runners.
# Give modern and legacy Android tools one isolated, explicit AVD directory.
android_root="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/freefootball-avd.XXXXXX")"
export ANDROID_SDK_HOME="$android_root"
export ANDROID_USER_HOME="$android_root/.android"
export ANDROID_EMULATOR_HOME="$ANDROID_USER_HOME"
export ANDROID_AVD_HOME="$ANDROID_USER_HOME/avd"
mkdir -p "$ANDROID_AVD_HOME"
avd_dir="$ANDROID_AVD_HOME/$avd_name.avd"
avd_descriptor="$ANDROID_AVD_HOME/$avd_name.ini"

# Start the host-level server prior to launching the emulator. Network/device
# selection is explicit for every command that actually contacts a device.
echo "Starting ADB server"
env -u ANDROID_SERIAL timeout -k 5 20 adb start-server
attached="$(env -u ANDROID_SERIAL timeout -k 5 15 adb devices)"
if grep -q '^emulator-5556[[:space:]]' <<< "$attached"; then
  echo "Refusing to overwrite or operate another emulator on port 5556" >&2
  exit 1
fi
export ANDROID_SERIAL="$serial"
adb_cmd() {
  timeout -k 5 "${ADB_TIMEOUT:-30}" adb -s "$serial" "$@"
}

echo "Creating isolated Android 35 AVD: $avd_name ($avd_dir)"
echo no | timeout -k 5 60 avdmanager create avd --name "$avd_name" --path "$avd_dir" --package 'system-images;android-35;google_apis;x86_64' --device pixel_6
if [[ ! -s "$avd_dir/config.ini" ]]; then
  echo "AVD manager did not create the requested config.ini" >&2
  find "$android_root" -maxdepth 4 -name '*.ini' -print >&2
  timeout -k 5 20 avdmanager list avd || true
  exit 1
fi
# The descriptor is small and only points to the AVD data directory created
# above. If an SDK version wrote it to a different home, register the verified
# config.ini in the same AVD home used by the emulator.
if [[ ! -s "$avd_descriptor" ]] || ! grep -Fxq "path=$avd_dir" "$avd_descriptor"; then
  echo "Registering verified AVD config in explicit Android AVD home"
  printf 'avd.ini.encoding=UTF-8
path=%s
path.rel=avd/%s.avd
target=android-35
' "$avd_dir" "$avd_name" > "$avd_descriptor"
fi
echo "Verified AVD config and descriptor:"
ls -l "$avd_dir/config.ini" "$avd_descriptor"
listed="$(timeout -k 5 20 emulator -list-avds)"
printf '%s
' "$listed"
grep -Fxq "$avd_name" <<< "$listed" || { echo "Emulator cannot discover the verified AVD" >&2; exit 1; }

gpu="${FF_EMULATOR_GPU:-lavapipe}"
case "$gpu" in lavapipe|swangle|swiftshader|software) ;; *) echo "Unexpected FF_EMULATOR_GPU: $gpu" >&2; exit 1;; esac
echo "Launching emulator (KVM; $gpu)"
emulator -avd "$avd_name" -port 5556 -no-window -no-audio -no-boot-anim -no-snapshot \
  -gpu "$gpu" -accel on -memory 3072 -cores 2 -netdelay none -netspeed full \
  -camera-front none -camera-back none > build/emulator.log 2>&1 &
emulator_pid=$!
cleanup() {
  local status=$?
  trap - EXIT
  # Shown on the public run page, where the full log needs a login.
  if (( status != 0 )) && [[ -n "${GITHUB_ACTIONS:-}" ]]; then
    echo "::error title=Android smoke test::Stopped after: $stage"
  fi
  set +e
  echo "Collecting emulator diagnostics (exit status $status)"
  local state
  state="$(ADB_TIMEOUT=8 adb_cmd get-state 2>/dev/null)"
  if [[ "$state" == device ]]; then
    ADB_TIMEOUT=20 adb_cmd logcat -d > build/android-logcat.txt 2>&1 || true
    ADB_TIMEOUT=12 adb_cmd exec-out screencap -p > build/android-screen.png || true
    ADB_TIMEOUT=10 adb_cmd emu kill || true
  fi
  # Only signal the emulator process started by this script, never other AVDs.
  kill "$emulator_pid" 2>/dev/null || true
  for unused in 1 2 3; do
    kill -0 "$emulator_pid" 2>/dev/null || break
    sleep 1
  done
  kill -KILL "$emulator_pid" 2>/dev/null || true
  wait "$emulator_pid" 2>/dev/null || true
  echo "Last emulator log lines:"
  tail -n 80 build/emulator.log || true
  exit "$status"
}
trap cleanup EXIT

# One bounded boot timeout instead of consecutive waits. Fail immediately if
# the emulator process dies, and surface progress even when ADB is offline.
echo "Waiting up to 300 seconds for Android to finish booting"
boot_deadline=$((SECONDS+300))
next_report=$SECONDS
booted=false
while (( SECONDS < boot_deadline )); do
  if ! kill -0 "$emulator_pid" 2>/dev/null; then
    echo "Emulator exited during boot" >&2
    exit 1
  fi
  state="$(ADB_TIMEOUT=6 adb_cmd get-state 2>/dev/null | tr -d '\r' || true)"
  boot=""
  if [[ "$state" == device ]]; then
    boot="$(ADB_TIMEOUT=8 adb_cmd shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    if [[ "$boot" == 1 ]]; then
      booted=true
      break
    fi
  fi
  if (( SECONDS >= next_report )); then
    printf 'Boot: adb=%s sys.boot_completed=%s, %ss remaining\n' "${state:-unavailable}" "${boot:-unset}" "$((boot_deadline-SECONDS))"
    tail -n 4 build/emulator.log || true
    next_report=$((SECONDS+15))
  fi
  sleep 3
done
[[ "$booted" == true ]] || { echo "Emulator boot timeout" >&2; exit 1; }

echo "Android boot complete; configuring the isolated device"
adb_cmd shell input keyevent 82
adb_cmd shell wm size 720x1280
adb_cmd shell wm density 240
adb_cmd shell settings put global window_animation_scale 0
adb_cmd shell settings put global transition_animation_scale 0
adb_cmd shell settings put global animator_duration_scale 0
# Suppress Android's first-use fullscreen confirmation on this disposable test AVD.
adb_cmd shell settings put secure immersive_mode_confirmations confirmed
# Hold the device upright first; the test rotates it later on.
# Ask the window manager directly: a slow boot can silently drop the settings
# and leave rotation following the (always upright) emulated sensor.
adb_cmd shell cmd window user-rotation lock 0
adb_cmd shell svc wifi disable
adb_cmd shell svc data disable
stage="Installing verified APK"; echo "$stage"
ADB_TIMEOUT=150 adb_cmd install -r build/Free-Football.apk
adb_cmd logcat -c
activity="$(adb_cmd shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$pkg" | tr -d '\r' | tail -1)"
[[ "$activity" == "$pkg/"* ]] || { echo "Missing launcher activity: $activity" >&2; exit 1; }

echo "Starting game activity: $activity"
ADB_TIMEOUT=90 adb_cmd shell am start -W -n "$activity"
sleep 12
pid="$(adb_cmd shell pidof "$pkg" | tr -d '\r')"
[[ -n "$pid" ]] || { echo "App exited after launch" >&2; exit 1; }

stage="Waiting for the rendered game menu marker"; echo "$stage"
for unused in $(seq 1 12); do
  adb_cmd logcat -d --pid "$pid" > build/android-game-log.txt
  if grep -q 'FF_MENU_READY' build/android-game-log.txt; then break; fi
  sleep 3
done
grep 'FF_MENU_READY' build/android-game-log.txt || { echo "Game did not report the rendered menu ready" >&2; exit 1; }
# Give the compositor time to deliver the newly drawn frame.
sleep 3
# take_screen FILE: capture the display and set width and height from the PNG.
take_screen() {
  width=0
  height=0
  ADB_TIMEOUT=15 adb_cmd exec-out screencap -p > "$1" || return 1
  dimensions="$(python3 -c 'import struct,sys; b=open(sys.argv[1],"rb").read(24); assert b[:8]==bytes([137,80,78,71,13,10,26,10]) and b[12:16]==b"IHDR"; w,h=struct.unpack(">II",b[16:24]); assert 100<=w<=10000 and 100<=h<=10000; print(w,h)' "$1" 2>/dev/null)" || return 1
  read -r width height <<< "$dimensions"
}
stage="Waiting for the portrait game menu"; echo "$stage"
for unused in 1 2 3 4 5; do
  if take_screen build/android-menu.png && (( height > width )); then break; fi
  sleep 3
done
(( height > width )) || { echo "Expected portrait activity, got ${width}x${height}" >&2; exit 1; }

echo "Starting a match via touch (${width}x${height})"
# The emulated GPU may be slow to finish the initial 3D scene; retry only
# while the explicit start marker has not appeared.
for unused in 1 2 3; do
  adb_cmd shell input tap "$((width/2))" "$((height/2+width*130/720))"
  sleep 4
  adb_cmd logcat -d --pid "$pid" > build/android-game-log.txt
  if grep -q 'FF_MATCH_STARTED' build/android-game-log.txt; then break; fi
done
grep 'FF_MATCH_STARTED' build/android-game-log.txt || { echo "Play button did not start the match" >&2; exit 1; }

stage="Executing first in-game strike via touchscreen"; echo "$stage"
# Mark a forward pass/shot at kickoff; try a short follow-up tap if the first
# gesture went through a transient UI boundary.
adb_cmd shell input swipe "$((width/2))" "$((height*65/100))" "$((width*55/100))" "$((height*42/100))" 450
sleep 3
adb_cmd logcat -d --pid "$pid" > build/android-game-log.txt
if ! grep -q 'FF_STRIKE' build/android-game-log.txt; then
  adb_cmd shell input tap "$((width*53/100))" "$((height*42/100))"
  sleep 4
fi
pid_after="$(adb_cmd shell pidof "$pkg" | tr -d '\r')"
[[ "$pid_after" == "$pid" ]] || { echo "Game crashed or restarted after touch input" >&2; exit 1; }
adb_cmd logcat -d --pid "$pid" > build/android-game-log.txt
grep 'FF_STRIKE' build/android-game-log.txt || { echo "No in-game strike confirmed" >&2; exit 1; }
# Do not treat a running process as proof of visible 3D rendering. Wait after
# the first strike and capture actual Android compositor pixels.
sleep 5
take_screen build/android-match-portrait.png
stage="Rotating the device to landscape during the match"; echo "$stage"
for unused in 1 2 3 4 5; do
  adb_cmd shell cmd window user-rotation lock 1
  sleep 4
  if take_screen build/android-match.png && (( width > height )); then break; fi
done
pid_after="$(adb_cmd shell pidof "$pkg" | tr -d '\r')"
[[ "$pid_after" == "$pid" ]] || { echo "Game crashed or restarted after rotation" >&2; exit 1; }
adb_cmd logcat -d --pid "$pid" > build/android-game-log.txt
if grep -Ei 'SCRIPT ERROR:|Parse Error:|FATAL EXCEPTION|Fatal signal|SceneShaderGLES3|Program linking failed|Fragment shader active uniforms|shader.*(compile|compilation|link).*(failed|error)|failed to (compile|link).*shader' build/android-game-log.txt; then
  echo "Fatal or rendering shader errors detected in app log" >&2
  exit 1
fi
stage="Checking the screenshots"
python3 ci/check-screenshot.py build/android-match-portrait.png portrait | tee build/android-render-check.txt
python3 ci/check-screenshot.py build/android-match.png landscape | tee -a build/android-render-check.txt
adb_cmd shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' | grep -F "$pkg"
echo "PASS: APK installed, launched offline, started a match, performed a strike and displayed the rendered football pitch and HUD in portrait and landscape."

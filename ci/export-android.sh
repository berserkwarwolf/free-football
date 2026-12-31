#!/usr/bin/env bash
# Requires Godot 4.8 + matching export templates, OpenJDK, SDK 36.
# Optional persistent signing key is supplied only via private repository secrets.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
: "${sdk:?Set ANDROID_SDK_ROOT or ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME}"
build_dir="$PWD/build"
mkdir -p "$build_dir"
settings="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-4.8.tres"
mkdir -p "$(dirname "$settings")"
# Keep unrelated local editor settings intact; generate a minimal resource if new.
python3 - "$settings" "$sdk" "$JAVA_HOME" <<'PY'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text() if p.exists() else '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
for name, value in [('android_sdk_path', sys.argv[2]), ('java_sdk_path',sys.argv[3])]:
    key = 'export/android/' + name
    line = f'{key} = "{value}"'
    pattern = r'(?m)^' + re.escape(key) + r'\s*=.*$'
    if re.search(pattern, s):
        s = re.sub(pattern, lambda _: line, s)
    else:
        s = s.rstrip() + '\n' + line + '\n'
p.write_text(s)
PY
umask 077
keydir="$(mktemp -d)"
trap 'rm -rf "$keydir"' EXIT
if [[ -n "${FREE_FOOTBALL_KEYSTORE_B64:-}" ]]; then
  : "${FREE_FOOTBALL_KEY_ALIAS:?Missing key alias}"
  : "${FREE_FOOTBALL_KEY_PASSWORD:?Missing key password}"
  printf '%s' "$FREE_FOOTBALL_KEYSTORE_B64" | base64 --decode > "$keydir/signing.keystore"
  alias="$FREE_FOOTBALL_KEY_ALIAS"
  password="$FREE_FOOTBALL_KEY_PASSWORD"
  signing="persistent"
else
  # Development signature, *not* a production signing identity.
  # This key is ephemeral and is never uploaded, cached or committed.
  keytool -genkeypair -keystore "$keydir/signing.keystore" \
    -storetype PKCS12 -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 3650 -dname 'CN=Free Football Development' -noprompt
  alias="androiddebugkey"
  password="android"
  signing="ephemeral"
fi
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$keydir/signing.keystore"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="$alias"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="$password"
# For CI version codes increment with each run; do not permanently edit local files.
preset_backup="$keydir/export_presets.cfg"
cp export_presets.cfg "$preset_backup"
trap 'cp "$preset_backup" export_presets.cfg; rm -rf "$keydir"' EXIT
if [[ "${GITHUB_RUN_NUMBER:-}" =~ ^[0-9]+$ ]]; then
  sed -i "s/^version\/code=.*/version\/code=$((10000+GITHUB_RUN_NUMBER))/" export_presets.cfg
  sed -i "s/^version\/name=.*/version\/name=\"0.1.0-build.${GITHUB_RUN_NUMBER}\"/" export_presets.cfg
fi
apk="$keydir/Free-Football.apk"
"$engine" --headless --path . --export-debug Android "$apk" 2>&1 | tee "$build_dir/android-export.log"
if grep -E 'SCRIPT ERROR:|Parse Error:|Failed to load script' "$build_dir/android-export.log"; then
  echo "Godot script error during export" >&2
  exit 1
fi
test -s "$apk"
tools="$sdk/build-tools/36.1.0"
"$tools/apksigner" verify --verbose --print-certs "$apk" | tee "$build_dir/apk-signature.txt"
"$tools/aapt" dump badging "$apk" | tee "$build_dir/apk-badging.txt"
grep -F "package: name='com.berserkwarwolf.freefootball'" "$build_dir/apk-badging.txt"
for arch in arm64-v8a armeabi-v7a x86_64; do
  grep -F "'$arch'" "$build_dir/apk-badging.txt"
done
mv "$apk" "$build_dir/Free-Football.apk"
printf '%s\n' "$signing" > "$build_dir/signing-mode.txt"
(cd "$build_dir"; sha256sum Free-Football.apk > Free-Football.apk.sha256)

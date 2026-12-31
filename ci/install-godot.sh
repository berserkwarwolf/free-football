#!/usr/bin/env bash
# Install matching official engine and templates; verify both upstream checksums.
set -Eeuo pipefail
version="4.8-stable"
base="https://github.com/godotengine/godot-builds/releases/download/$version"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
engine="Godot_v${version}_linux.x86_64.zip"
templates="Godot_v${version}_export_templates.tpz"
for filename in "$engine" "$templates" SHA512-SUMS.txt; do
  curl --location --fail --retry 3 --silent --show-error "$base/$filename" -o "$filename"
done
for filename in "$engine" "$templates"; do
  # Only check the two files we downloaded, not every platform in the list.
  awk -v f="$filename" '{name=$2; sub(/^\*/, "",name); if (name==f) print $0}' SHA512-SUMS.txt | sha512sum --check --strict -
done
unzip -q "$engine"
mkdir -p "$HOME/.local/bin"
install -m 755 "Godot_v${version}_linux.x86_64" "$HOME/.local/bin/godot-freefootball"
if [[ -n "${GITHUB_PATH:-}" ]]; then
  echo "$HOME/.local/bin" >> "$GITHUB_PATH"
fi
unzip -q "$templates" -d "$work/unpacked"
dest="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.8.stable"
mkdir -p "$dest"
install -m 644 "$work/unpacked/templates/android_debug.apk" "$dest/"
install -m 644 "$work/unpacked/templates/android_release.apk" "$dest/"
printf '%s\n' 4.8.stable > "$dest/version.txt"
"$HOME/.local/bin/godot-freefootball" --version

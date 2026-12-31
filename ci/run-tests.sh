#!/usr/bin/env bash
# Also works locally: GODOT=godot bash ci/run-tests.sh
set -Eeuo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
mkdir -p build/test-logs
run_checked() {
  local log="$1"
  shift
  timeout --signal=TERM --kill-after=15 180 "$engine" --headless --path . "$@" 2>&1 | tee "$log"
  if grep -E 'SCRIPT ERROR:|Parse Error:|Failed to load script' "$log"; then
    echo "Godot script error in $log" >&2
    return 1
  fi
}
run_checked build/test-logs/import.log --editor --import
shopt -s nullglob
tests=(tests/test_*.gd)
if ((${#tests[@]}==0)); then
  echo "No regression tests found; CI must not publish an untested app." >&2
  exit 1
fi
for test_file in "${tests[@]}"; do
  run_checked "build/test-logs/$(basename "$test_file" .gd).log" --script "$test_file"
done
run_checked build/test-logs/launch.log --quit-after 180

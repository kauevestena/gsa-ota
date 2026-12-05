#!/usr/bin/env bash
# Boot the standalone title and evaluate the shared camera inputs.
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo "usage: bash tools/verify.sh SHARED_SPEC_CHECKOUT" >&2
  exit 2
fi
spec=$(cd "$1" && pwd -P)
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
godot=${GODOT:-godot}
python=${PYTHON:-python3}
expected=$(cat "$root/SPEC_REVISION")
if [[ $(git -C "$spec" rev-parse HEAD) != "$expected" ||
      -n $(git -C "$spec" status --porcelain --untracked-files=no) ]]; then
  echo "Use a clean gsa-spec checkout at $expected" >&2
  exit 1
fi
evidence="$root/evidence"
mkdir -p "$evidence"
runtime=$(mktemp -d)
trap 'rm -rf "$runtime"' EXIT
export XDG_DATA_HOME="$runtime/data" XDG_CONFIG_HOME="$runtime/config" XDG_CACHE_HOME="$runtime/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
if [[ $("$godot" --version) != '4.7.2.stable.official.ed1daf0bf' ]]; then
  echo "Use the official standard Godot 4.7.2 build" >&2
  exit 1
fi
run() {
  local log=$1
  shift
  "$@" 2>&1 | tee "$evidence/$log"
  if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:' "$evidence/$log"; then
    echo "Unexpected engine error in $log" >&2
    exit 1
  fi
}
run import.log "$godot" --headless --path "$root/game" --editor --import
run boot.log "$godot" --headless --path "$root/game" -- --boot-smoke
grep -Fxq GSA_OTA_TITLE_READY "$evidence/boot.log"
"$python" "$spec/tools/check_camera.py"
revision=$(git -C "$root" rev-parse HEAD)
rm -f "$evidence/camera-results.json"
run camera.log "$godot" --headless --path "$root/game" --script res://science/camera_conformance.gd -- \
  "$spec/fixtures/mms-camera/0.2.0/inputs.json" "$evidence/camera-results.json" "$revision"
"$python" "$spec/tools/check_camera.py" --results "$evidence/camera-results.json"
"$python" "$spec/tools/check_facade.py"
facade="$spec/fixtures/mms-facade/0.3.0"
rm -f "$evidence/facade-results.json"
run facade.log "$godot" --headless --path "$root/game" --script res://science/facade_conformance.gd -- \
  "$facade/inputs.json" "$facade/evaluation.json" "$evidence/facade-results.json" "$revision"
"$python" "$spec/tools/check_facade.py" --results "$evidence/facade-results.json"

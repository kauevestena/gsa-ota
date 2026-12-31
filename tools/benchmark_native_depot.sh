#!/usr/bin/env bash
# Isolated ordinary keyboard route. Software rendering when requested;
# frame intervals are not a hardware FPS guarantee. No personal save access.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
godot=${GODOT:-godot}
runtime=$(mktemp -d)
trap 'rm -rf -- "$runtime"' EXIT
export XDG_DATA_HOME="$runtime/data" XDG_CONFIG_HOME="$runtime/config" XDG_CACHE_HOME="$runtime/cache"
export GSA_OTA_TEST_DATA="$XDG_DATA_HOME"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$GSA_OTA_TEST_DATA/.ota-depot-test-marker"
[[ "$("$godot" --version)" == 4.7.2.stable.official.ed1daf0bf* ]]
"$godot" --headless --path "$root/game" --editor --import
"$godot" --headless --path "$root/game" --script res://tests/drive_survey_smoke.gd -- --profile-meter-self-test
"$godot" --headless --path "$root/game" --script res://tests/drive_survey_smoke.gd -- --action-milestone-self-test
python3 "$root/tools/observe_native_action_process.py" "$godot" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy \
  --disable-vsync --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/drive_survey_smoke.gd -- --native-profile

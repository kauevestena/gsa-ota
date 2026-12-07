#!/usr/bin/env bash
# Record the ordinary survey route, without touching any player profile.
set -euo pipefail
[[ $# -eq 1 ]] || { echo "Usage: bash tools/record_street.sh OUTPUT_DIR" >&2; exit 2; }
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
mkdir -p "$1"
out=$(cd "$1" && pwd -P)
runtime=$(mktemp -d)
trap 'rm -rf "$runtime"' EXIT
export XDG_DATA_HOME="$runtime/data" XDG_CONFIG_HOME="$runtime/config" XDG_CACHE_HOME="$runtime/cache"
export GSA_OTA_TEST_DATA="$XDG_DATA_HOME"
export GSA_OTA_CAPTURE_REVIEW_DIR="$out"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
touch "$XDG_DATA_HOME/.ota-depot-test-marker"
app=${GODOT:-godot}
{
  printf 'Commit: %s\n' "$(git -C "$root" rev-parse HEAD)"
  printf 'Godot: %s\n' "$("$app" --version)"
  printf 'Platform: %s\n' "$(uname -sm)"
  printf 'Renderer: GL Compatibility; 30 FPS; normal keyboard actions. Encoded size reported below.\n'
  printf 'Route: title, walk, four corners, brake and capture, recollect, deliver, return to title.\n'
} | tee "$out/review-route.log"
# Software rendering can reach the final route marker just beyond 210 s.
# Keep the recording finite, with room for the title return and AVI close.
timeout 300s xvfb-run -a -s '-screen 0 1280x720x24' "$app" \
  --display-driver x11 --audio-driver Dummy --fixed-fps 30 --resolution 800x450 \
  --write-movie "$runtime/route.avi" --path "$root/game" \
  --script res://tests/drive_survey_smoke.gd -- --review-route \
  2>&1 | tee -a "$out/review-route.log"
grep -Fxq GSA_OTA_DRIVEN_SURVEY_DELIVERED "$out/review-route.log"
grep -Fxq GSA_OTA_DRIVEN_CAPTURE_GLANCE_RENDERED "$out/review-route.log"
test -s "$out/street-saved-shot-before.png"
test -s "$out/street-saved-shot-confirmed.png"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instances were leaked at exit' "$out/review-route.log"; then
  echo 'Unexpected Godot error or leaked instance during recording' >&2
  exit 1
fi
ffmpeg -hide_banner -loglevel error -y -i "$runtime/route.avi" \
  -map 0:v:0 -map 0:a:0 -vf fps=30 -c:v libx264 -threads 2 -preset fast -crf 23 \
  -pix_fmt yuv420p -c:a aac -b:a 112k -movflags +faststart "$runtime/route.mp4"
ffmpeg -hide_banner -i "$runtime/route.mp4" -map 0:a:0 -af volumedetect -f null - \
  2>"$runtime/audio.log"
# Reject a missing or effectively silent mix, not merely a missing audio stream.
awk '/max_volume:/ { if ($(NF-1) + 0 > -50 && $(NF-1) != "-inf") ok=1 }
     END { exit !ok }' "$runtime/audio.log"
grep 'max_volume:' "$runtime/audio.log" | tee -a "$out/review-route.log"
ffprobe -v error -show_entries format=duration:stream=codec_type,codec_name,width,height \
  -of compact "$runtime/route.mp4" | tee -a "$out/review-route.log"
mv "$runtime/route.mp4" "$out/review-route.mp4"

#!/usr/bin/env bash
# Diagnostic only: isolate the Mesa compiled shader cache without touching the
# user's cache, game settings or saves. Run under Xvfb on a single CI machine.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
game=$(realpath "$1")
godot=$(realpath "$2")
out=$(realpath -m "$3")
mkdir -p "$out"
runtime=$(mktemp -d)
trap 'rm -rf -- "$runtime"' EXIT
export LIBGL_ALWAYS_SOFTWARE=1 MESA_SHADER_CACHE_DISABLE=false MESA_SHADER_CACHE_SHOW_STATS=true
run() {
  local label="$1" cache="$2"
  export XDG_DATA_HOME="$runtime/$label/data" XDG_CONFIG_HOME="$runtime/$label/config" XDG_CACHE_HOME="$runtime/$label/cache"
  export MESA_SHADER_CACHE_DIR="$runtime/mesa-$cache"
  mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$MESA_SHADER_CACHE_DIR"
  touch "$XDG_DATA_HOME/.ota-depot-test-marker"
  timeout 60s "$godot" --display-driver x11 --rendering-method gl_compatibility --audio-driver Dummy --disable-vsync \
    --fixed-fps 60 --resolution 960x540 --path "$game" --script "$root/entry_cache_probe.gd" 2>&1 | tee "$out/$label.log"
  grep -q '^GSA_OTA_ENTRY_CACHE_PROFILE ' "$out/$label.log"
  ! grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$out/$label.log"
}
for rep in 1 2; do
  run "cold-$rep" "pair-$rep"
  run "warm-$rep" "pair-$rep"
  run "fresh-$rep" "fresh-$rep"
done
python3 - "$out" <<'PY'
import json, pathlib, sys
folder=pathlib.Path(sys.argv[1])
def row(label):
    line=next(l for l in (folder/f"{label}.log").read_text().splitlines() if l.startswith("GSA_OTA_ENTRY_CACHE_PROFILE "))
    d=json.loads(line.split(" ",1)[1])
    assert d["renderer"]=="gl_compatibility"
    assert 0 < d["scene_ready_us"] <= d["first_draw_us"]
    assert d["ready_to_draw_us"]==d["first_draw_us"]-d["scene_ready_us"]
    return d
rows={f"{kind}-{i}":row(f"{kind}-{i}") for i in (1,2) for kind in ("cold","warm","fresh")}
print(json.dumps(rows, indent=2))
# Any discrepancy in first frame is a reason to investigate, not a speedup.
print("first_frame_exact",len({d["first_frame_sha256"] for d in rows.values()})==1)
PY

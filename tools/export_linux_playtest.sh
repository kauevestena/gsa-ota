#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
if [[ $# != 2 ]]; then
    echo "Usage: bash tools/export_linux_playtest.sh TEMPLATE_DIR OUTPUT_DIR" >&2
    exit 2
fi

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
inputs=$(realpath -- "$1")
mkdir -p -- "$2"
output=$(realpath -- "$2")
godot=${GODOT:-godot}
version=$("$godot" --version)
[[ "$version" == 4.7.2.stable.official.ed1daf0bf* ]]
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"

archive=Godot_v4.7.2-stable_export_templates.tpz
(
    cd "$inputs"
    sha256sum -c <<'SUMS'
f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011  Godot_v4.7.2-stable_export_templates.tpz
b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80  GODOT-LICENSE.txt
cb1980c88089573bcacd7221d777c689bb8bbd778799f24c27fca0fe5f774d6d  GODOT-COPYRIGHT.txt
SUMS
)
templates="$XDG_DATA_HOME/godot/export_templates/4.7.2.stable"
package="$work/gsa-ota-linux-x86_64"
mkdir -p -- "$templates" "$package"
unzip -qj "$inputs/$archive" templates/linux_release.x86_64 templates/version.txt -d "$templates"
chmod +x "$templates/linux_release.x86_64"

"$godot" --headless --path "$root/game" --import
"$godot" --headless --fixed-fps 30 --path "$root/game" \
    --script "$root/tools/generate_torso_geometry.gd" -- "$work/torso_geometry.zst" --verify-producer
cmp "$root/game/street/torso_geometry.zst" "$work/torso_geometry.zst"
"$godot" --headless --fixed-fps 30 --path "$root/game" \
    --script "$root/tools/generate_headwear_samples.gd" -- "$work/headwear_samples.zst" --verify-producer
cmp "$root/game/street/headwear_samples.zst" "$work/headwear_samples.zst"
"$godot" --headless --path "$root/game" \
    --script "$root/tools/generate_fleet_surfaces.gd" -- "$work/fleet_surfaces.zst"
cmp "$root/game/street/fleet_surfaces.zst" "$work/fleet_surfaces.zst"
"$godot" --headless --path "$root/game" \
    --script "$root/tools/generate_parked_geometry.gd" -- "$work/parked_pickup_samples.zst" "$work/parked_panelvan_samples.zst" --verify-producer
cmp "$root/game/street/parked_pickup_samples.zst" "$work/parked_pickup_samples.zst"
cmp "$root/game/street/parked_panelvan_samples.zst" "$work/parked_panelvan_samples.zst"
"$godot" --headless --path "$root/game" --export-release "Linux Playtest" "$package/gsa-ota.x86_64"
test -x "$package/gsa-ota.x86_64"
cp -- "$inputs/GODOT-LICENSE.txt" "$inputs/GODOT-COPYRIGHT.txt" "$package/"
revision=$(git -C "$root" rev-parse HEAD)
printf 'Source: %s\nGodot: %s\nPlatform: Linux x86_64\n' "$revision" "$version" > "$package/BUILD.txt"
cat > "$package/PLAY.txt" <<'PLAY'
Open a terminal here and run ./gsa-ota.x86_64. No Godot or GTA installation is required.
Choose Explore the Depot Quarter. Use WASD to jog or drive; hold Shift to walk. Press E
to enter or exit the survey car at a stop, Space to brake, and Esc to return. Hold R to look behind the
car. In the car, F starts or resumes the survey, C captures, Q checks quality, and
Enter delivers. Press J to cycle the three original local radio stations or Radio Off;
[ and ] adjust music volume. Three original instrumental tracks are bundled. Appropriately licensed local Ogg Vorbis
recordings may override them; invalid or missing selections are silent. See the README.

Choose Gimbalina’s Park Sprint for a separate bicycle practice.
W/S pedal or reverse, A/D steer, Space brakes, R retries, and Esc returns to Title.
Qualifying bicycle best times are saved separately. This does not pay Coords or change a campaign save.
PLAY

# Test the exact tarball, outside the source tree. The portable executable has its own PCK.
tar -czf "$work/gsa-ota-linux-x86_64.tar.gz" -C "$work" gsa-ota-linux-x86_64
mkdir "$work/review"
tar -xzf "$work/gsa-ota-linux-x86_64.tar.gz" -C "$work/review"
(
    cd "$work/review/gsa-ota-linux-x86_64"
    timeout 20s ./gsa-ota.x86_64 --headless -- --boot-smoke --verify-viaduct-lesson 2>&1 | tee "$work/title.log"
    timeout 20s ./gsa-ota.x86_64 --headless -- --boot-smoke --verify-drainage-practice 2>&1 | tee "$work/drainage-practice.log"
    grep -Fxq 'GSA_OTA_HIST02_DRAINAGE_PRACTICE_PACKAGED_PASS 12' "$work/drainage-practice.log"
    ! grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instances were leaked at exit' "$work/drainage-practice.log"
    grep -Fxq GSA_OTA_TITLE_READY "$work/title.log"
    grep -Fxq 'GSA_OTA_PACKAGED_VIADUCT_LESSON_PASS 3' "$work/title.log"
    grep -Fxq GSA_OTA_PACKAGED_VIADUCT_GRID_PASS "$work/title.log"
    timeout 20s ./gsa-ota.x86_64 --headless -- --boot-street-smoke --verify-torso-bank --verify-headwear-bank --verify-grain-bank --verify-parked-geometry-bank --verify-vehicle-atlas-lazy --verify-radio-pack \
        2>&1 | tee "$work/street.log"
    grep -Fxq GSA_OTA_STREET_READY "$work/street.log"
    grep -Fxq 'GSA_OTA_TORSO_BANK_ACTIVE 6' "$work/street.log"
    grep -Fxq 'GSA_OTA_WARDROBE_PAINTER_LAZY_PASS' "$work/street.log"
    grep -Fxq 'GSA_OTA_HEADWEAR_BANK_ACTIVE 4 2 4' "$work/street.log"
    grep -Fxq 'GSA_OTA_STREET_GRAIN_BANK_ACTIVE 15' "$work/street.log"
    grep -Fxq 'GSA_OTA_PARKED_GEOMETRY_BANK_LAZY_PASS 2' "$work/street.log"
    grep -Fxq 'GSA_OTA_VEHICLE_ATLAS_PACKAGED_LAZY_PASS' "$work/street.log"
    grep -Fxq 'GSA_OTA_PACKAGED_RADIO_ASSETS_PASS 3' "$work/street.log"
    # Measure a cold keyboard entry in a standalone native run without
    # enabling bank probes (their explicit regeneration would skew timing).
    timeout 20s ./gsa-ota.x86_64 --headless --fixed-fps 60 --resolution 960x540 -- --boot-street-smoke --measure-street-entry \
        2>&1 | tee "$work/street-timing.log"
    grep -Fxq GSA_OTA_STREET_READY "$work/street-timing.log"
    awk '/^GSA_OTA_STREET_ENTRY_TIMING_US / { n++; if (NF != 5 || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ || $4 !~ /^[0-9]+$/ || $5 !~ /^[0-9]+$/ || $2+$3+$4 != $5 || $5 <= 0) bad=1 } END { exit (n!=1 || bad) }' "$work/street-timing.log"
    echo GSA_OTA_STREET_ENTRY_TIMING_PASS
    timeout 20s ./gsa-ota.x86_64 --headless -- --boot-park-sprint-smoke 2>&1 | tee "$work/park.log"
    grep -Fxq GSA_OTA_PACKAGED_PARK_SPRINT_PASS "$work/park.log"
    if grep -E 'SCRIPT ERROR:|(^|[[:space:]])ERROR:' "$work/title.log" "$work/street.log" "$work/street-timing.log" "$work/park.log"; then
        exit 1
    fi
)
install -m 0644 "$work/gsa-ota-linux-x86_64.tar.gz" "$output/"
(cd "$output" && sha256sum gsa-ota-linux-x86_64.tar.gz > SHA256SUMS.txt)

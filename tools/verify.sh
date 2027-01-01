#!/usr/bin/env bash
# Boot the standalone title and evaluate the shared camera inputs.
set -euo pipefail
if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "usage: bash tools/verify.sh SHARED_SPEC_CHECKOUT [all|campaign-character|vehicle-survey]" >&2
  exit 2
fi
shard=${2:-all}
case "$shard" in
  all|campaign-character|vehicle-survey) ;;
  *) echo "Unknown verification shard: $shard" >&2; exit 2 ;;
esac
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
if [[ "$shard" != vehicle-survey ]]; then
run boot.log "$godot" --headless --path "$root/game" -- --boot-smoke
grep -Fxq GSA_OTA_TITLE_READY "$evidence/boot.log"
run survey-later-panels.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_later_panels_smoke.gd
grep -Fxq 'GSA_OTA_LATER_PANEL_EXACT_PASS 6' "$evidence/survey-later-panels.log"

run street-radio.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_radio_smoke.gd
grep -Fxq GSA_OTA_STREET_RADIO_PASS "$evidence/street-radio.log"
grep -Fxq 'GSA_OTA_STREET_RADIO_PACK_SELECTION_PASS 3' "$evidence/street-radio.log"
run radio-assets.log "$python" "$root/tools/check_radio_pack.py" "$root/game"
grep -Fxq 'GSA_OTA_RADIO_FILE_MANIFEST_PASS 3' "$evidence/radio-assets.log"

run story-briefing.log "$godot" --headless --audio-driver Dummy --path "$root/game" --script res://tests/story_briefing_smoke.gd
grep -Fxq GSA_OTA_STORY_BRIEFING_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_CAMPAIGN_PREMISE_PASS "$evidence/story-briefing.log"
run campaign-intro.log "$godot" --headless --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --path "$root/game" --script res://tests/campaign_intro_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_CAMPAIGN_INTRO_PASS 2' "$evidence/campaign-intro.log"
run landmark-occupation-drill.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/landmark_occupation_drill_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_LANDMARK_DRILL_PASS 9' "$evidence/landmark-occupation-drill.log"
grep -Fxq GSA_OTA_LANDMARK_DRILL_KEYBOARD_PASS "$evidence/landmark-occupation-drill.log"
run golden-egg-practice.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/golden_egg_practice_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_GOLDEN_EGG_REPLAY_PASS 10' "$evidence/golden-egg-practice.log"
grep -Fxq GSA_OTA_GOLDEN_EGG_PRACTICE_KEYBOARD_PASS "$evidence/golden-egg-practice.log"
run projection-cards.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/story_projection_cards_smoke.gd
run projection-card-claims.log "$godot" --headless --path "$root/game" --script res://tests/projection_card_claims_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_PROJECTION_CARD_CLAIMS_PASS 10' "$evidence/projection-card-claims.log"
printf '%s  %s\n' 91490e4a3ad727b5c0dba9a360ccc5511bfff1ee61fdf15ef9d6250146ed8d60 "$root/game/campaign/original_collectible_coordinates.json" | sha256sum -c -
run original-collectible-coordinates.log "$godot" --headless --path "$root/game" --script res://tests/original_collectible_coordinates_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_COLLECTIBLE_COORDINATES_PASS 8 6 7 40' "$evidence/original-collectible-coordinates.log"
run collectible-coordinate-archive.log "$godot" --headless --audio-driver Dummy --resolution 960x540 --path "$root/game" --script res://tests/collectible_coordinate_archive_smoke.gd
grep -Fxq 'GSA_OTA_COLLECTIBLE_COORDINATE_ARCHIVE_PASS 8 6 40 2' "$evidence/collectible-coordinate-archive.log"

run gimbalina-recovery.log "$godot" --headless --path "$root/game" --script res://tests/gimbalina_recovery_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_GIMBALINA_RECOVERY_PASS 21' "$evidence/gimbalina-recovery.log"
run gimbalina-practice.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/gimbalina_practice_smoke.gd
grep -Fxq 'GSA_OTA_GIMBALINA_PRACTICE_KEYBOARD_PASS 21' "$evidence/gimbalina-practice.log"
grep -Fxq 'GSA_OTA_GIMBALINA_ORIGINAL_SUBTITLE_PASS 2' "$evidence/gimbalina-practice.log"
grep -Fxq 'GSA_OTA_GIMBALINA_ATTITUDE_BANK_PRACTICE_PASS 8 2' "$evidence/gimbalina-practice.log"
printf '%s  %s\n' 1a5d9046684305573ba7c77ae3e6fadec24fe87ebd1f4a1a4af646cbd395b964 "$root/game/campaign/gimbalina_voice.json" | sha256sum -c -
run blooper-album.log "$godot" --headless --path "$root/game" --script res://tests/blooper_album_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_BLOOPER_ALBUM_PASS 11' "$evidence/blooper-album.log"
# Exact shared catalog b789ddd870ea7934ca2637ae5c02741aa41a69dc at shared 5711a58bf613cb01d9ba5a199e0f450fca9c55d2.
printf '%s  %s\n' ee245c72a49fdd24b52bbd6ea3ae4693bc29292e6079fecf571c9c19980a1eb2 \
  "$root/game/campaign/fleet_cosmetic_catalog.json" | sha256sum -c -
# Canonical Game Spec SHA: 70e496c653240e20b33fd13c4fe04667abf71e1c. No evidence image output.
printf '%s  %s\n' 18fb13764001a83591da408db673519e792949cbe79e1415acab622ee2f0d0ef \
  "$root/game/campaign/city_detour_cases.json" | sha256sum -c -
printf '%s  %s\n' '507e92ece4b0705e969e22f25cd4c6ec5ec6f7e2178c010938412fb4b481560f' \
  "$root/game/campaign/sao_datum_news.json" | sha256sum -c -
printf '%s  %s\n' '430ca0253b64ee5842364d07e94379232c61fc5849cdae587712f4b6c9a65197' \
  "$root/game/campaign/historical_geodesy_reference.json" | sha256sum -c -
printf '%s  %s\n' '1000a7ed0ecc64366e7db5b8013ee280f47fb4eb494f4f3198c439c1e7179644' \
  "$root/game/campaign/orla_tropica_radio.json" | sha256sum -c -
printf '%s  %s\n' 'd3b1dd70bca08655ea0133b5f40e722ac3f1219ea9ecbbb095cd446f903cfb8c' \
  "$root/game/campaign/geopedia_time_sync.json" | sha256sum -c -
printf '%s  %s\n' 'ca6282c7821d5cf203591927c5e4d0de3115c3d2decd6ef041d9aa636f41e751' \
  "$root/game/campaign/campaign_mentor_voices.json" | sha256sum -c -
printf '%s  %s\n' '952a78b83bdabdfa01b90bb6c579eb0cf68d544ac6c939cabcd142472ef615d3' \
  "$root/game/campaign/geodesy_fm_original.json" | sha256sum -c -
printf '%s  %s\n' '245c21b98e56cf61ec31fb2ebf22857b75d8c538d2f2229a16ebbc45a045598b' \
  "$root/game/campaign/mount_revision_reference.json" | sha256sum -c -
printf '%s  %s\n' '0f88d3a4471028473f951c1216189a5f3dd2e74b13249b0dfebe56e3f7aaf659' \
  "$root/game/campaign/hist03_original_voices.json" | sha256sum -c -
run city-detour-reference.log "$godot" --headless --path "$root/game" --script res://tests/city_detour_reference_smoke.gd
grep -Fxq "GSA_OTA_ORIGINAL_CITY_DETOUR_REFERENCE_PASS 14" "$evidence/city-detour-reference.log"
printf '%s  %s\n' '4415a9f9cff031f28d290a209513e5bb4fa9e2e02261e392bbba7548235ff0e3' "$root/game/science/original_city_event_lifecycle.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_CITY_EVENT_LIFECYCLE_PASS 10 5' "$evidence/city-detour-reference.log"
run city-event-lifecycle-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/city_event_lifecycle_ui_smoke.gd
grep -Fxq 'GSA_OTA_CITY_EVENT_LIFECYCLE_UI_PASS 2' "$evidence/city-event-lifecycle-ui.log"
printf '%s  %s\n' '1802b50fd4cd138eefb278b625bcd42d771d4ef7fe62ff8bef1c155561a04677' "$root/game/science/original_van_rig.json" | sha256sum -c -
run original-van-rig.log "$godot" --headless --path "$root/game" --script res://tests/original_van_rig_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_VAN_RIG_PASS 3 2 5 4' "$evidence/original-van-rig.log"
run original-van-rig-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_van_rig_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_VAN_RIG_UI_PASS 2' "$evidence/original-van-rig-ui.log"
printf '%s  %s\n' '459564fa2c6dbef24f06c62df1078dfd1f5ba087bab64d8ccf26e6ceb03a10ac' "$root/game/science/original_pickup_rig.json" | sha256sum -c -
run original-pickup-rig.log "$godot" --headless --path "$root/game" --script res://tests/original_pickup_rig_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_PICKUP_RIG_PASS 3 5 4' "$evidence/original-pickup-rig.log"
run original-pickup-rig-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_pickup_rig_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_PICKUP_RIG_UI_PASS 2' "$evidence/original-pickup-rig-ui.log"
printf '%s  %s\n' 'e2194c03c8617408d42ed12c07e78b25c5bbbae5e516a172c076ec937d987132' "$root/game/science/original_kombi_rig.json" | sha256sum -c -
run original-kombi-rig.log "$godot" --headless --path "$root/game" --script res://tests/original_kombi_rig_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_KOMBI_RIG_PASS 5 7 8 4' "$evidence/original-kombi-rig.log"
run original-kombi-rig-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_kombi_rig_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_KOMBI_RIG_UI_PASS 2' "$evidence/original-kombi-rig-ui.log"
printf '%s  %s\n' '50b67dfff284c6ad0b04121668963975a1ff21e7f7d468616ba37baa6f50e206' "$root/game/science/original_octree_store.json" | sha256sum -c -
run original-octree-store.log "$godot" --headless --path "$root/game" --script res://tests/original_octree_store_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_OCTREE_STORE_PASS 5 4 3 7 3 3' "$evidence/original-octree-store.log"
grep -Fxq 'GSA_OTA_ORIGINAL_OCTREE_PREFLIGHT_PASS 8 5 6' "$evidence/original-octree-store.log"
run original-octree-store-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_octree_store_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_OCTREE_STORE_UI_PASS 2' "$evidence/original-octree-store-ui.log"
grep -Fxq 'GSA_OTA_ORIGINAL_OCTREE_PREFLIGHT_UI_PASS 2' "$evidence/original-octree-store-ui.log"
printf '%s  %s\n' '79fdd54b57664ac457b6bbce6a9808b797cc5693959144c63af7947981d6f26f' "$root/game/science/original_l6_scan_clock.json" | sha256sum -c -
run original-l6-scan-clock.log "$godot" --headless --path "$root/game" --script res://tests/original_l6_scan_clock_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_L6_SCAN_CLOCK_PASS 8 8 3' "$evidence/original-l6-scan-clock.log"
run original-l6-scan-clock-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_l6_scan_clock_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_L6_SCAN_CLOCK_UI_PASS 2' "$evidence/original-l6-scan-clock-ui.log"
printf '%s  %s\n' '81beb0649d2cbab1284e5c3c70ac126e01cd868ca91ae23cd08c673c8d1e5d27' "$root/game/campaign/original_entry_platform_camera_rigs.json" | sha256sum -c -
printf '%s  %s\n' '4a5cb5df573d2908d792fc2b25030b4947e83e99978ab3e206425fc420f27ef9' "$root/game/campaign/original_camera_rig_overlap_summary.json" | sha256sum -c -
printf '%s  %s\n' '52f1d17fd0ff9fc612a1a51400a4a93c3fcca9c19ae43033659dd9e84cc74299' "$root/game/campaign/original_lidar_material_response.json" | sha256sum -c -
printf '%s  %s\n' '02c5ab5613de8c7f2fcf6f08dd07eff3d0e1331568480327f1ce5d78ac7087b4' "$root/game/campaign/original_bilingual_glossary.json" | sha256sum -c -
run original-glossary.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_glossary_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_BILINGUAL_GLOSSARY_PASS 31 62' "$evidence/original-glossary.log"
run reference-briefing-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/reference_briefing_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_REFERENCE_BRIEFING_IDLE_SCOPE_PASS 7' "$evidence/reference-briefing-idle-scope.log"
run rain-practice-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/rain_practice_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_RAIN_PRACTICE_IDLE_SCOPE_PASS 7' "$evidence/rain-practice-idle-scope.log"
run finale-practice-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/finale_practice_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_FINALE_PRACTICE_IDLE_SCOPE_PASS 5' "$evidence/finale-practice-idle-scope.log"
run bus-viaduct-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/bus_viaduct_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_BUS_VIADUCT_IDLE_SCOPE_PASS 5' "$evidence/bus-viaduct-idle-scope.log"
run control-works-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/control_works_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_CONTROL_WORKS_IDLE_SCOPE_PASS 6' "$evidence/control-works-idle-scope.log"
run intro-layout-idle-scope.log "$godot" --headless --path "$root/game" --script res://tests/intro_layout_idle_native.gd -- --scope-only
grep -Fxq 'GSA_OTA_INTRO_LAYOUT_IDLE_SCOPE_PASS 3' "$evidence/intro-layout-idle-scope.log"
printf '%s  %s\n' 'b0898d4d152998cbaa06915dfbd49e7ee3dce7d1d1162ea183b21940b8c45f44' "$root/game/science/original_territory_score_trace.json" | sha256sum -c -
run original-territory-score.log "$godot" --headless --path "$root/game" --script res://tests/original_territory_score_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_TERRITORY_SCORE_PASS 17 12' "$evidence/original-territory-score.log"
run original-territory-zones.log "$godot" --headless --path "$root/game" --script res://tests/original_territory_zones_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_TERRITORY_ZONES_PASS 13 17 104' "$evidence/original-territory-zones.log"
run original-territory-survey-context.log "$godot" --headless --path "$root/game" --script res://tests/original_territory_survey_context_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_TERRITORY_SURVEY_CONTEXT_PASS 13 14 3' "$evidence/original-territory-survey-context.log"
run original-countermeasure-score.log "$godot" --headless --path "$root/game" --script res://tests/original_countermeasure_score_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_COUNTERMEASURE_SCORE_PASS 19 9 12 4' "$evidence/original-countermeasure-score.log"
run original-calm-policy.log "$godot" --headless --path "$root/game" --script res://tests/original_calm_policy_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_CALM_POLICY_PASS 18 5' "$evidence/original-calm-policy.log"
printf '%s  %s\n' '0ad029bec764181b55e676cf6b1175b86c3aa089ea44a409d942c62c4fd5522e' "$root/game/science/original_wheel_dmi.json" | sha256sum -c -
printf '%s  %s\n' '1ab681c61b2de9d5e160a9d5d6b8cd7cf5c9f5be17a7f622fb900c9ec1eb6eaf' "$root/game/science/original_zupt_sequence.json" | sha256sum -c -
run original-dmi-zupt.log "$godot" --headless --path "$root/game" --script res://tests/original_dmi_zupt_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_DMI_ZUPT_PASS 11 12 17' "$evidence/original-dmi-zupt.log"
run original-dmi-zupt-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/original_dmi_zupt_ui_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_DMI_ZUPT_UI_PASS 4' "$evidence/original-dmi-zupt-ui.log"
printf '%s  %s\n' 'c1d6ff1ca04c674f6c38fcb172d81477d2bf7287718430875bee512362e2adbb' "$root/game/science/original_city_camera_environment.json" | sha256sum -c -
run original-city-camera-environment.log "$godot" --headless --path "$root/game" --script res://tests/original_city_camera_environment_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_CITY_CAMERA_ENVIRONMENT_PASS 14 7' "$evidence/original-city-camera-environment.log"
run original-city-lens-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0" --city-lens-only
grep -Fxq 'GSA_OTA_GEOPEDIA_CITY_LENS_PASS 2' "$evidence/original-city-lens-ui.log"
printf '%s  %s\n' '64cd9cb14ec40666c027f62a8c6458d1a3ceff4a61f61b3b02de31c60dedf97b' "$root/game/science/original_city_lens_cleaning.json" | sha256sum -c -
run original-city-lens-cleaning.log "$godot" --headless --path "$root/game" --script res://tests/original_city_lens_cleaning_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_CITY_LENS_CLEANING_PASS 4 23 1' "$evidence/original-city-lens-cleaning.log"
run original-city-clean-ui.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0" --city-clean-only
grep -Fxq 'GSA_OTA_GEOPEDIA_CITY_CLEAN_PASS 2' "$evidence/original-city-clean-ui.log"
run geopedia.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0"
grep -Fxq 'GSA_OTA_GEOPEDIA_CITY_LENS_PASS 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_ORIGINAL_ENTRY_CAMERA_RIG_PASS 4 20 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_ORIGINAL_RIG_OVERLAP_PASS 6 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_ORIGINAL_LIDAR_MATERIAL_PASS 6 11 2' "$evidence/geopedia.log"
printf '%s  %s\n' '84d1e235cd5b42e14183ba280ed75c90e22a8ba199371e7d537144669f7f5e1a' "$root/game/campaign/original_faction_visual_identity.json" | sha256sum -c -
printf '%s  %s\n' 'fabe298c3a347594a7bb00a783ecf379076f11dcb4a75ec9d34d10b7e563a91f' "$root/game/campaign/sao_datum_faction_catalog.json" | sha256sum -c -
run faction-identity.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/faction_identity_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_FACTION_IDENTITY_PASS 5 10' "$evidence/faction-identity.log"
grep -Fxq 'GSA_OTA_CALM_POLICY_UI_PASS 2' "$evidence/faction-identity.log"
grep -Fxq 'GSA_OTA_ORIGINAL_NAVIGATION_MAP_PASS 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_ORIGINAL_NAVIGATION_INITIALIZATION_PASS 4 2' "$evidence/geopedia.log"
printf '%s  %s\n' 13c1829e46f9e030228b9979875fb61482efcf7b2847cb5404d7c8f285e3f41e "$root/game/campaign/original_navigation_initialization.json" | sha256sum -c -
printf '%s  %s\n' a60b92af2b895eeed6787951bf9df8c34621a80a51720810c8cf83c2475af311 "$root/game/campaign/original_navigation_overlay.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_ORIGINAL_LIDAR_PREVIEW_PASS 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_CANONICAL_L4_FACADE_FAN_PASS 100 6 2' "$evidence/geopedia.log"
printf '%s  %s\n' 163638dba6740f34e96c0a992d0add1b71e9f37adb82b8704dd83de7c490ee18 "$root/game/campaign/original_lidar_preview_diagnostic.json" | sha256sum -c -
printf '%s  %s\n' '0fa0111351a5c6b664822b994de3b80f808b7a2b1f0f5fdf310ebae671d3b59f' "$root/game/campaign/original_l4_facade_fan.json" | sha256sum -c -
grep -Fxq GSA_OTA_GEOPEDIA_DRAINAGE_RAIN_PASS "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_ORIGINAL_HIST02_BRIEFING_PASS 3 2' "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_HIST02_ORIGINAL_LOCAL_SUMMARY_PASS 2' "$evidence/geopedia.log"
printf '%s  %s\n' 6206deaed1a60ebb66e6856cd7bc8cd571af3aa6b11eb93645ca64ffa045f9af "$root/game/campaign/hist02_original_briefing.json" | sha256sum -c -
printf '%s  %s\n' 0ba5d4a7d46dbea6583813977c88a475291cb3d72e20c8ada8bbfc9907ba5343 "$root/game/campaign/hist02_original_voices.json" | sha256sum -c -
grep -Fxq "GSA_OTA_GEOPEDIA_PRIVACY_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' 906f60adbab304e914fd42787e95a73c928507df681da3ffb64fb17bd293bb7b "$root/game/campaign/hist_01_selected_privacy_reference.json" | sha256sum -c -
run hist01-selected-privacy.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_selected_privacy_smoke.gd
grep -Fxq "GSA_OTA_HIST01_SELECTED_PRIVACY_PASS 12 3" "$evidence/hist01-selected-privacy.log"
grep -Fxq "GSA_OTA_GEOPEDIA_EXPOSURE_PASS 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORIGINAL_ACTIVITY_ARCHIVES_PASS 4" "$evidence/geopedia.log"
printf '%s  %s\n' a982d03c299fcffca12bb99114e6f94d12e01a508fbe45cc698fa42a65a3d3f9 "$root/game/campaign/original_workshop_cues.json" | sha256sum -c -
printf '%s  %s\n' 0b487ea014f8fbc49dd04689fa8de584d928203ae183c478fb35459076d3b738 "$root/game/campaign/original_field_dispatch.json" | sha256sum -c -
grep -Fxq "GSA_OTA_ORIGINAL_LEVER_RETURN_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' b3878372cfc22b75c7429c0260446a24c6d878443ab56ae4c2651d25ed9ba53d "$root/game/campaign/geopedia_lever_arm.json" | sha256sum -c -
printf '%s  %s\n' 20adc01d408dce1817bf0d6aa43dab73ba646b52784f0d7afa87c0e35eddb958 "$root/game/campaign/original_test_track_cue.json" | sha256sum -c -
printf '%s  %s\n' b97bcf56db2a6bc5feb28ff341a0032261a006efabf7b989edf5a50142a1a101 "$root/game/campaign/geopedia_exposure.json" | sha256sum -c -
printf '%s  %s\n' dba64bb10b40d67adbf40b00e17f33da8b9ce39d5427238149c56d8aeb995c7d "$root/game/campaign/original_radio_locales.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_ORIGINAL_RADIO_LOCALES_PASS 6' "$evidence/geopedia.log"
printf '%s  %s\n' a23ba7bf658fa0b67179247adc4d3ffdb93889edf5bb1776139899fd9941e96f "$root/game/campaign/geopedia_privacy.json" | sha256sum -c -
grep -Fxq "GSA_OTA_GEOPEDIA_CAMERA_PARALLAX_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_TIME_SYNC_PASS 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_FACTIONS_PASS 5" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_SHARED_FACTION_CATALOG_PASS 10" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_ORIGINAL_PORT_FOREMAN_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' 57f1d3d8a81a6ec6294f282b2de0441e293e1a0c08f4cee2e108d66eda7ce091 "$root/game/campaign/port_foreman_cue.json" | sha256sum -c -
grep -Fxq "GSA_OTA_GEODESY_FM_TRANSCRIPTS_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_PARK_SPRINT_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' a25565bfff0ebb7d88bdf4af8f344cdf56183c34ffe58e0ba514b49c0438e9b1 "$root/game/campaign/proc_parque_offers.json" | sha256sum -c -
run park-photo-reference.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/park_photo_reference_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_PARK_PHOTO_REFERENCE_PASS 6 2' "$evidence/park-photo-reference.log"
grep -Fxq "GSA_OTA_GEOPEDIA_FLEET_REFERENCE_PASS 9" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_CITY_DETOURS_PASS 4" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_SAO_DATUM_NEWS_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_DISPATCH_PAYPHONE_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' 2e27539fdbbd6bb8b98ee9437111d990aa9bc9f92a7ecabde7aeedb84065f243 "$root/game/campaign/dispatch_payphone.json" | sha256sum -c -
grep -Fxq "GSA_OTA_GEOPEDIA_HISTORICAL_MARKS_PASS 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORLA_TROPICA_TRANSCRIPTS_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_ORIGINAL_TIME_SYNC_PASS 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_GEOPEDIA_TRAJECTORY_DRIFT_PASS 2" "$evidence/geopedia.log"
printf '%s  %s\n' 0d347b6c3102cdd0248d9ac451a9564ae5a8f484377447de6c5390986a3d45cf "$root/game/campaign/geopedia_trajectory_drift.json" | sha256sum -c -
printf '%s  %s\n' a6263ac485d962e445f831782320717c82bf608e2496fdc4199130d9e6dfda58 "$root/game/campaign/geopedia_lidar_occlusion.json" | sha256sum -c -
printf '%s  %s\n' 76cf0e5a7ef50b21274ce922dad6be39b7fa403bdd8a25a6c2f541157ff38598 "$root/game/campaign/geopedia_camera_calibration.json" | sha256sum -c -
printf '%s  %s\n' b30236b9db5aa291d9591237c49c9f2b52ab644a47d776609aa776e74d8ba944 "$root/game/campaign/geopedia_lidar_returns.json" | sha256sum -c -
printf '%s  %s\n' f04337ad6bda237923135b9eb737ae585ee26a8da8787de08d37632dd03bb2e0 "$root/game/campaign/geopedia_base_rtk_ppk.json" | sha256sum -c -
printf '%s  %s\n' 9f566c613d0767eb8c109aa9f41d7fda12c2d564056ae562fa8bca3b6ebb2878 "$root/game/science/original_dgnss_base_rental.json" | sha256sum -c -
printf '%s  %s\n' 441718f9110249a230e20fe1c788fa48001ee2d2f36550aee0dcc9e7b73082ad "$root/game/science/original_dgnss_rover_gates.json" | sha256sum -c -
printf '%s  %s\n' b5f6238b3fef6e0337f34fa3ab360b3bb50f2e4b3572e91529a57a069c8164c8 "$root/game/science/original_ppk_preflight.json" | sha256sum -c -
printf '%s  %s\n' 36e9fb5ddbcfdf968e74a1a64716fffa9f142be499fbe50425206476f2a5df74 "$root/game/science/original_ppk_control_gate.json" | sha256sum -c -
run original-differential-reference.log "$godot" --headless --path "$root/game" --script res://tests/original_differential_reference_smoke.gd
run differential-geopedia.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/differential_geopedia_smoke.gd
grep -Fxq 'GSA_OTA_ORIGINAL_DIFFERENTIAL_REFERENCE_PASS 23 14 20 14' "$evidence/original-differential-reference.log"
grep -Fxq 'GSA_OTA_DIFFERENTIAL_GEOPEDIA_PASS 8' "$evidence/differential-geopedia.log"
grep -Fxq "GSA_OTA_CAMPAIGN_MENTOR_VOICES_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORIGINAL_CAMPAIGN_RESPONSES_PASS 33 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORIGINAL_CAMPAIGN_RECORDING_IDS_PASS 33" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORIGINAL_CAMPAIGN_COMMISSIONERS_PASS 11 2" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_ORIGINAL_CHAPTER_CUTSCENES_PASS 11 2" "$evidence/geopedia.log"
printf '%s  %s\n' 0dbd4bdf8e96f6a8a9820b5a5261f89ecd4e5726c8ecc5b39dc195a6980ef76b "$root/game/campaign/original_campaign_cutscenes.json" | sha256sum -c -
printf '%s  %s\n' 9d192d93e721837a49d6e5aa2c6672bea2fb9fe598d17ca60d355d5090127673 "$root/game/campaign/original_campaign_commissioners.json" | sha256sum -c -
grep -Fxq "GSA_OTA_GEODESY_FM_ORIGINAL_ARCHIVE_PASS 3" "$evidence/geopedia.log"
grep -Fxq "GSA_OTA_MOUNT_REVISION_REFERENCE_PASS 4" "$evidence/geopedia.log"
grep -Fxq 'GSA_OTA_GEOPEDIA_BORESIGHT_ARCHIVE_PASS 2 2' "$evidence/geopedia.log"
printf '%s  %s\n' 225f8f60d5870197e4725250c6bf28d37378bd946a21392804d1da8af0a3c7dd \
  "$root/game/campaign/geopedia_boresight.json" | sha256sum -c -
printf '%s  %s\n' 7c120f3cfa7a97c95d7802a2c214f69491c8bc7e949b6a4bbf124ab886b818c4 \
  "$root/game/campaign/geopedia_dmi_zupt.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_GEOPEDIA_DMI_ZUPT_PASS 2' "$evidence/geopedia.log"
run imu-archive.log "$godot" --headless --fixed-fps 60 --path "$root/game" \
  --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0" --imu-archive-only
grep -Fxq 'GSA_OTA_GEOPEDIA_IMU_ARCHIVE_PASS 2' "$evidence/imu-archive.log"
run rmse-archive.log "$godot" --headless --fixed-fps 60 --path "$root/game" \
  --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0" --rmse-archive-only
grep -Fxq 'GSA_OTA_GEOPEDIA_RMSE_ARCHIVE_PASS 2' "$evidence/rmse-archive.log"
printf '%s  %s\n' 6aa620ee8086709e68c7f9c114d9339833376e8101904963fac0ade25cbeee5d "$root/game/campaign/geopedia_rmse.json" | sha256sum -c -
printf '%s  %s\n' a59214049b16cf75d3fd97c50306487a29b96cd0e06e0555079c8bca9848d168 "$root/game/campaign/geopedia_imu_ins.json" | sha256sum -c -
run sidewalk-summary.log "$godot" --headless --fixed-fps 60 --path "$root/game" \
  --script res://tests/story_geopedia_smoke.gd -- "$spec/fixtures/hist-01-image-coverage/0.1.0" --sidewalk-summary-only
grep -Fxq 'GSA_OTA_HIST03_ORIGINAL_LOCAL_SUMMARY_PASS 2' "$evidence/sidewalk-summary.log"
printf '%s  %s\n' 7abb3446452de1215d78d14b587538fa8a0016bf53c0a03fd91f5249dafa2aa9 "$root/game/campaign/hist03_original_briefing.json" | sha256sum -c -
grep -Fxq "GSA_OTA_HIST03_ORIGINAL_BRIEF_PASS 8" "$evidence/geopedia.log"
run survey-coverage-warmup.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_coverage_warmup_smoke.gd
grep -Fxq GSA_OTA_SURVEY_COVERAGE_WARMUP_PASS "$evidence/survey-coverage-warmup.log"
if ! grep -Fxq GSA_OTA_SURVEY_COVERAGE_WARMUP_LOW_CPU_PASS "$evidence/survey-coverage-warmup.log"; then
  grep -Fxq 'GSA_OTA_HUD_FIRST_PANEL_RUN_PASS 24' "$evidence/survey-coverage-warmup.log"
fi
mkdir -p "$runtime/empty-prompt"
touch "$runtime/empty-prompt/.ota-depot-test-marker"
run survey-first-prompt-preflight.log env XDG_DATA_HOME="$runtime/empty-prompt" GSA_OTA_TEST_DATA="$runtime/empty-prompt" \
  "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_empty_prompt_render_smoke.gd -- --preflight-only
grep -Fxq 'GSA_OTA_HUD_FIRST_PROMPT_PREFLIGHT_PASS 2' "$evidence/survey-first-prompt-preflight.log"
mkdir -p "$runtime/first-capture"
touch "$runtime/first-capture/.ota-depot-test-marker"
run survey-first-capture-preflight.log env XDG_DATA_HOME="$runtime/first-capture" GSA_OTA_TEST_DATA="$runtime/first-capture" \
  "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
    --script res://tests/survey_empty_prompt_render_smoke.gd -- --preflight-only --first-capture
grep -Fxq 'GSA_OTA_HUD_FIRST_CAPTURE_PREFLIGHT_PASS 2' "$evidence/survey-first-capture-preflight.log"
run survey-coverage-worker-exit.log "$godot" --headless --path "$root/game" --script res://tests/survey_coverage_worker_exit_smoke.gd
grep -Fxq GSA_OTA_HUD_WORKER_EXIT_PASS "$evidence/survey-coverage-worker-exit.log"
for locale in en pt; do
  home="$runtime/boarding-font-$locale"
  mkdir -p "$home"
  run "boarding-font-$locale.log" env XDG_DATA_HOME="$home" \
    "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
    --script res://tests/boarding_coverage_start_smoke.gd -- "--$locale"
done
grep -Fxq 'GSA_OTA_BOARDING_COVERAGE_DELAY_PASS en_US' "$evidence/boarding-font-en.log"
grep -Fxq 'GSA_OTA_BOARDING_COVERAGE_DELAY_PASS pt_BR' "$evidence/boarding-font-pt.log"
home="$runtime/boarding-font-late-cancel"
mkdir -p "$home"
run boarding-font-late-cancel.log env XDG_DATA_HOME="$home" \
  "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/boarding_coverage_start_smoke.gd -- --late-cancel
grep -Fxq 'GSA_OTA_BOARDING_COVERAGE_LATE_CANCEL_PASS en_US' "$evidence/boarding-font-late-cancel.log"
run player-jog-hand-census.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/player_jog_hand_curl_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PLAYER_JOG_HAND_CENSUS_PASS' "$evidence/player-jog-hand-census.log"
run street-display-settings.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_display_settings_smoke.gd
grep -Fxq GSA_OTA_STREET_DISPLAY_SETTINGS_PASS "$evidence/street-display-settings.log"
run park-sprint-head.log "$godot" --headless --path "$root/game" --script res://tests/park_sprint_head_smoke.gd
grep -Fxq 'GSA_OTA_PARK_SPRINT_HEAD_PASS 12' "$evidence/park-sprint-head.log"
park_runtime="$runtime/park-sprint"
mkdir -p "$park_runtime"/{data,config,cache}
touch "$park_runtime/data/.ota-park-sprint-test-marker"
run park-sprint-keyboard.log env XDG_DATA_HOME="$park_runtime/data" XDG_CONFIG_HOME="$park_runtime/config" \
  XDG_CACHE_HOME="$park_runtime/cache" GSA_OTA_TEST_DATA="$park_runtime/data" \
  "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/park_sprint_keyboard_smoke.gd
grep -Fxq 'GSA_OTA_PARK_SPRINT_BICYCLE_TICKS_PASS 10' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_RIDER_COUNTERLEAN_PASS 3360' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_SPRINT_CAREER_UNCHANGED_PASS' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_RESULTS_IDLE_LIFECYCLE_PASS 2' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_UNTIMED_START_IDLE_PASS' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_MISSED_CROSSING_READOUT_PASS' "$evidence/park-sprint-keyboard.log"
grep -Fxq 'GSA_OTA_PARK_SPRINT_BEST_TIME_PASS' "$evidence/park-sprint-keyboard.log"
mkdir -p "$park_runtime/records-witness"
touch "$park_runtime/records-witness/.park-record-test"
run park-sprint-records.log env GSA_OTA_PARK_RECORDS_TEST_DIR="$park_runtime/records-witness" \
  "$godot" --headless --path "$root/game" --script res://tests/park_sprint_records_smoke.gd
grep -Fxq 'GSA_OTA_PARK_SPRINT_RECORD_STORAGE_PASS' "$evidence/park-sprint-records.log"
grep -Fxq 'GSA_OTA_PARK_SPRINT_KEYBOARD_PASS 2' "$evidence/park-sprint-keyboard.log"
run park-sprint-replay.log "$godot" --headless --path "$root/game" --script res://tests/park_sprint_replay_smoke.gd
grep -Fxq 'GSA_OTA_PARK_SPRINT_REPLAY_PASS 13' "$evidence/park-sprint-replay.log"
grep -Fxq GSA_OTA_STORY_PROJECTION_CARDS_PASS "$evidence/projection-cards.log"
grep -Fxq GSA_OTA_UNIVERSITY_CONTROL_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq "GSA_OTA_UNIVERSITY_OFFER_BOARD_PASS 10" "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_STATIC_READING_IDLE_SCOPE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_PORT_WORKS_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_GHOST_ORIGINAL_VAN_GATE_PASS "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_PORT_WORKS_FIELD_PAD_PRACTICE_PASS 13' "$evidence/story-briefing.log"
run works-briefing.log "$godot" --headless --resolution 960x540 --fixed-fps 60 --path "$root/game" --script res://tests/story_briefing_smoke.gd -- --works-locale-only
grep -Fxq 'GSA_OTA_HIST10_ORIGINAL_LOCAL_BRIEF_PASS 2' "$evidence/works-briefing.log"
printf '%s  %s\n' 1243ecba2f143c9029490b746e6da7305fc6891f8f32c34ed4ed6048e81b6779 "$root/game/campaign/hist10_original_briefing.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_HIST11_ORIGINAL_LOCAL_BRIEF_PASS 2' "$evidence/story-briefing.log"
run serra-field-cues.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/serra_field_cue_archive_smoke.gd
grep -Fxq 'GSA_OTA_HIST09_FIELD_CUE_ARCHIVE_PASS 14 2' "$evidence/serra-field-cues.log"
run works-field-cues.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/works_field_cue_archive_smoke.gd
grep -Fxq 'GSA_OTA_HIST10_FIELD_CUE_ARCHIVE_PASS 15 2' "$evidence/works-field-cues.log"
run finale-field-cues.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/finale_field_cue_archive_smoke.gd
grep -Fxq 'GSA_OTA_HIST11_FIELD_CUE_ARCHIVE_PASS 14 2' "$evidence/finale-field-cues.log"
printf '%s  %s\n' 655be5c9d7ae690aa21037b83ede9f5cdbb43ce79566fd309f44dfdc5cf622af "$root/game/campaign/hist11_original_briefing.json" | sha256sum -c -
grep -Fxq GSA_OTA_HIST11_PAD_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_MATCHING_PAD_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_OFFICE_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_CLOUD_GRID_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_CLOUD_GRID_IDLE_LIFECYCLE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_CLOUD_PLANES_PRACTICE_PASS "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST11_PAVEMENT_PRACTICE_PASS "$evidence/story-briefing.log"
run finale-prepared-memo.log "$godot" --headless --path "$root/game" --script res://tests/hist_11_pavement_display_memo_smoke.gd
grep -Fxq GSA_OTA_HIST11_PAVEMENT_DISPLAY_MEMO_PASS "$evidence/finale-prepared-memo.log"
grep -Fxq GSA_OTA_HIST11_PAVEMENT_IDLE_LIFECYCLE_PASS "$evidence/finale-prepared-memo.log"
run hist-11-cloud-grid.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_cloud_grid_smoke.gd -- "$spec/fixtures/hist-11-sector-cloud-grid/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_CLOUD_GRID_PASS 8 boundaries, 4 coverage and density cases' "$evidence/hist-11-cloud-grid.log"
run hist-11-cloud-planes.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_cloud_planes_smoke.gd -- \
  "$spec/fixtures/hist-11-sector-cloud-planes/0.1.0" "$spec/fixtures/hist-11-sector-geometry/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_CLOUD_PLANES_PASS 4 original-rule shared fixtures' "$evidence/hist-11-cloud-planes.log"
run hist-11-pavement-qc.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_pavement_qc_smoke.gd -- "$spec/fixtures/hist-11-sector-pavement-qc/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_PAVEMENT_QC_PASS 9 original-rule shared fixtures' "$evidence/hist-11-pavement-qc.log"
run hist-11-strip-support.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_strip_support_smoke.gd -- "$spec/fixtures/hist-11-sector-strip-support/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_STRIP_SUPPORT_PASS 9 original-rule shared stations' "$evidence/hist-11-strip-support.log"
run hist-11-pavement-fit.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_pavement_fit_smoke.gd -- "$spec/fixtures/hist-11-sector-pavement-fit/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_PAVEMENT_FIT_PASS 9 original-rule shared stations' "$evidence/hist-11-pavement-fit.log"
cmp "$root/game/campaign/hist_11_pavement_practice_inputs.json" "$spec/fixtures/hist-11-sector-pavement-replay/0.1.0/inputs.json"
run hist-11-pavement-replay.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_pavement_replay_smoke.gd -- "$spec/fixtures/hist-11-sector-pavement-replay/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_PAVEMENT_REPLAY_PASS 61/64 and 60/64 original-rule stations' "$evidence/hist-11-pavement-replay.log"
grep -Fxq 'GSA_OTA_HIST11_VALIDATED_STATION_BIN_PASS 8' "$evidence/hist-11-pavement-replay.log"
run hist-11-sector-review.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist_11_sector_review_smoke.gd -- "$spec/fixtures/hist-11-sector-delivery/0.1.0"
grep -Fxq 'GSA_OTA_HIST11_SECTOR_REVIEW_PASS 7' "$evidence/hist-11-sector-review.log"
run hist-11-calendar-window.log "$godot" --headless --path "$root/game" --script res://tests/hist_11_calendar_window_smoke.gd
grep -Fxq 'GSA_OTA_HIST11_CALENDAR_WINDOW_PASS 8' "$evidence/hist-11-calendar-window.log"
grep -Fxq 'GSA_OTA_HIST11_CALENDAR_PRACTICE_PASS' "$evidence/hist-11-calendar-window.log"
run hist-11-office-rollup.log "$godot" --headless --path "$root/game" --script res://tests/hist_11_office_rollup_smoke.gd
grep -Fxq 'GSA_OTA_HIST11_OFFICE_ROLLUP_PASS 6' "$evidence/hist-11-office-rollup.log"
grep -Fxq 'GSA_OTA_HIST11_OFFICE_ROLLUP_PRACTICE_PASS' "$evidence/hist-11-office-rollup.log"
run hist-08-calendar-window.log "$godot" --headless --path "$root/game" --script res://tests/hist08_rain_calendar_window_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_CALENDAR_WINDOW_PASS 5' "$evidence/hist-08-calendar-window.log"
grep -Fxq 'GSA_OTA_HIST08_CALENDAR_PRACTICE_PASS' "$evidence/hist-08-calendar-window.log"
grep -Fxq 'GSA_OTA_HIST08_RAIN_WEATHER_REFERENCE_PASS 9' "$evidence/hist-08-calendar-window.log"
run hist-11-point-view.log "$godot" --headless --path "$root/game" --script res://tests/hist_11_point_view_practice_smoke.gd
grep -Fxq 'GSA_OTA_HIST11_POINT_VIEW_POLICY_PASS 10' "$evidence/hist-11-point-view.log"
grep -Fxq 'GSA_OTA_HIST11_POINT_VIEW_PRACTICE_PASS' "$evidence/hist-11-point-view.log"
grep -Fxq 'GSA_OTA_HIST11_POINT_VIEW_IDLE_LIFECYCLE_PASS' "$evidence/hist-11-point-view.log"
grep -Fxq 'GSA_OTA_HIST11_POINT_DRAW_CACHE_PASS' "$evidence/hist-11-point-view.log"
run hist-10-works-geometry.log "$godot" --headless --path "$root/game" --script res://tests/hist_10_works_geometry_smoke.gd
run hist-10-works-office-panels.log "$godot" --headless --path "$root/game" --script res://tests/hist_10_works_office_panels_smoke.gd
grep -Fxq "GSA_OTA_HIST10_WORKS_GEOMETRY_PASS 14" "$evidence/hist-10-works-geometry.log"
run hist-10-works-range.log "$godot" --headless --path "$root/game" --script res://tests/hist_10_works_range_smoke.gd
grep -Fxq "GSA_OTA_HIST10_WORKS_RANGE_PASS 6" "$evidence/hist-10-works-range.log"
run grounded-turn-floor.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/grounded_turn_floor_smoke.gd
run late-jog-pivot.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/late_jog_pivot_smoke.gd
grep -Fxq GSA_OTA_LATE_JOG_PIVOT_PASS "$evidence/late-jog-pivot.log"
run walk-reverse-release.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/walk_reverse_release_smoke.gd
grep -Fxq 'GSA_OTA_WALK_REVERSAL_DISPLAY_PASS 3' "$evidence/walk-reverse-release.log"
run walk-reverse-arms.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/walk_reverse_arms_smoke.gd
grep -Fxq 'GSA_OTA_WALK_REVERSE_ARMS_PASS 6' "$evidence/walk-reverse-arms.log"
run walk-reverse-rise.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/walk_reverse_rise_smoke.gd
grep -Fxq "GSA_OTA_WALK_REVERSE_RISE_PASS 6" "$evidence/walk-reverse-rise.log"
run relaxed-replant.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/relaxed_replant_smoke.gd
grep -Fxq 'GSA_OTA_RELAXED_REPLANT_SCOPE_PASS 8' "$evidence/relaxed-replant.log"
run pace-release-origin.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/pace_release_origin_smoke.gd
grep -Fxq 'GSA_OTA_PACE_RELEASE_ORIGIN_EXACT_PASS 2048 479' "$evidence/pace-release-origin.log"
run released-jog-support.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/released_jog_support_smoke.gd
grep -Fxq GSA_OTA_RELEASED_JOG_SUPPORT_PASS "$evidence/released-jog-support.log"
run jog-toe-off.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/jog_toe_off_smoke.gd
grep -Fxq "GSA_OTA_JOG_TOE_OFF_SCOPE_PASS 6" "$evidence/jog-toe-off.log"
run jog-air-rejoin.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/jog_air_rejoin_smoke.gd
grep -Fxq "GSA_OTA_JOG_AIR_REJOIN_SCOPE_PASS 6" "$evidence/jog-air-rejoin.log"
grep -Fxq GSA_OTA_GROUNDED_TURN_FLOOR_PASS "$evidence/grounded-turn-floor.log"
grep -Fxq GSA_OTA_GROUNDED_QUARTER_TURN_FLOOR_PASS "$evidence/grounded-turn-floor.log"
grep -Fxq 'GSA_OTA_HIST04_SIGNS_VOICES_BRIEF_PASS 3' "$evidence/story-briefing.log"
printf '%s  %s\n' a61cf59a9c212f580435e207d13c8884bde6d2b39ecca40f315b534f01f3315f \
  "$root/game/campaign/hist04_original_voices.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_HIST04_ORIGINAL_BRIEF_PASS 8' "$evidence/story-briefing.log"
printf '%s  %s\n' 14338f50b3d609423d4156fab10970342a17e6c9c063bb3614402c65e49934da \
  "$root/game/campaign/hist01_original_voices.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_HIST01_ORIGINAL_BRIEF_PASS 8' "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_HIST01_ORIGINAL_LOCAL_SUMMARY_PASS 2' "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_HIST01_ORIGINAL_TUTORIAL_LABELS_PASS 2' "$evidence/story-briefing.log"
printf '%s  %s\n' 7b3ed25166b1feaebe29d46e1f8d614ceae89970eb034d0b6ef0de6d20b1c68c "$root/game/campaign/hist01_original_briefing.json" | sha256sum -c -


grep -Fxq GSA_OTA_HIST05_REFERENCE_BRIEF_PASS "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_HIST05_ORIGINAL_LOCAL_BRIEF_PASS 2' "$evidence/story-briefing.log"
printf '%s  %s\n' e9ea315b7d87a818f7a6131e24c02c992dce5279140b19e6ec43ad4dd5e8f4cf "$root/game/campaign/hist05_original_briefing.json" | sha256sum -c -
grep -Fxq 'GSA_OTA_HIST05_REFERENCE_VOICES_PASS 4' "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST05_DELIVERY_CLOCK_BRIEF_PASS "$evidence/story-briefing.log"
# Exact shared synthetic face-scope inputs and independently stored answers.
printf '%s  %s\n' a71d20d20bc800512ba1b645e2e790f0d12b982928dc07caa918933b5d0f176c "$root/game/campaign/hist05_scope_inputs.json" | sha256sum -c -
printf '%s  %s\n' ac81305d07c6ee4f109134c146f6e0baecce8ac77c9131ab3499e2f61f6e80b6 "$root/game/tests/hist05_scope_expected.json" | sha256sum -c -
run hist05-scope-practice.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/hist05_scope_practice_smoke.gd
grep -Fxq 'GSA_OTA_BUS_INTERMEDIATE_FACE_SCOPE_PASS 2' "$evidence/hist05-scope-practice.log"
grep -Fxq 'GSA_OTA_BUS_FACE_SCOPE_PRACTICE_PASS 2' "$evidence/hist05-scope-practice.log"
# Exact shared fictional relative-check cases, not a campaign save.
printf '%s  %s\n' 4fc34d2e0bce5ad9429876d9b754b74bd0c3fac75799df102743dcb425976c1d "$root/game/campaign/hist03_relative_cases.json" | sha256sum -c -
run hist03-relative-practice.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/hist03_relative_practice_smoke.gd
grep -Fxq 'GSA_OTA_HIST03_RELATIVE_PRACTICE_PASS 5 2' "$evidence/hist03-relative-practice.log"
# Exact fictional optional signage examples; not HIST-04 acceptance.
printf '%s  %s\n' 2f7d4a09badee12019bf831e75b5118f663abf5f3c97505bf54014cb68be40c7 "$root/game/campaign/proc_placas_relative_pairs.json" | sha256sum -c -
run optional-sign-pairs-practice.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/optional_sign_pair_practice_smoke.gd
grep -Fxq 'GSA_OTA_OPTIONAL_SIGN_PAIRS_PASS 6 2' "$evidence/optional-sign-pairs-practice.log"

grep -Fxq GSA_OTA_HIST06_REFERENCE_BRIEF_PASS "$evidence/story-briefing.log"
grep -Fxq "GSA_OTA_HIST06_ORIGINAL_SPEAKERS_PASS 3" "$evidence/story-briefing.log"
run hist-08-original-ranges.log "$godot" --headless --path "$root/game" --script res://tests/hist08_original_range_practice.gd
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_RANGE_STATIONS_PASS 12' "$evidence/hist-08-original-ranges.log"
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_RANGE_REPLAY_PASS 6' "$evidence/hist-08-original-ranges.log"
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_RANGES_PRACTICE_PASS' "$evidence/hist-08-original-ranges.log"
run hist-08-original-polar-office.log "$godot" --headless --path "$root/game" --script res://tests/hist08_original_polar_office_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_POLAR_OFFICE_PASS 7' "$evidence/hist-08-original-polar-office.log"
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_POLAR_PRACTICE_PASS' "$evidence/hist-08-original-polar-office.log"
run hist-08-original-office-density.log "$godot" --headless --path "$root/game" --script res://tests/hist08_original_office_density_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_OFFICE_DENSITY_PASS 6' "$evidence/hist-08-original-office-density.log"
grep -Fxq "GSA_OTA_HIST08_ORIGINAL_OFFICE_KEY_PASS" "$evidence/hist-08-original-office-density.log"
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_OFFICE_DENSITY_PRACTICE_PASS' "$evidence/hist-08-original-office-density.log"
run hist-08-original-office-panels.log "$godot" --headless --path "$root/game" --script res://tests/hist08_original_office_panels_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PASS 7' "$evidence/hist-08-original-office-panels.log"
grep -Fxq 'GSA_OTA_HIST08_PANEL_WINDOW_EXACT_PASS' "$evidence/hist-08-original-office-panels.log"
grep -Fxq 'GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PRACTICE_PASS' "$evidence/hist-08-original-office-panels.log"
run hist-08-cumulative-office.log "$godot" --headless --path "$root/game" --script res://tests/hist08_cumulative_office_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_CUMULATIVE_OFFICE_PASS 5' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_CUMULATIVE_SHARED_SAMPLES_PASS' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_CROPPED_HANDOFF_PASS' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_VALIDATED_FILTER_INDEX_PASS' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_PANEL_CANDIDATE_EXACT_PASS 9' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_PANEL_ADAPTIVE_PASS 3' "$evidence/hist-08-cumulative-office.log"
grep -Fxq 'GSA_OTA_HIST08_CUMULATIVE_OFFICE_PRACTICE_PASS' "$evidence/hist-08-cumulative-office.log"
run hist-08-rain-recipe.log "$godot" --headless --path "$root/game" --script res://tests/hist08_rain_filter_smoke.gd
grep -Fxq 'GSA_OTA_HIST08_RAIN_RECIPE_PASS 7' "$evidence/hist-08-rain-recipe.log"
grep -Fxq 'GSA_OTA_HIST08_RAIN_NEIGHBOR_ORDER_PASS 128' "$evidence/hist-08-rain-recipe.log"
grep -Fxq 'GSA_OTA_HIST08_RAIN_INTEGER_GRID_PASS 130' "$evidence/hist-08-rain-recipe.log"
grep -Fxq 'GSA_OTA_HIST08_POSITION_HANDOFF_PASS 6' "$evidence/hist-08-rain-recipe.log"
grep -Fxq 'GSA_OTA_HIST08_PACKED_NEIGHBOR_SUPPORT_PASS 6' "$evidence/hist-08-rain-recipe.log"
grep -Fxq 'GSA_OTA_HIST08_COMPACT_NEIGHBOR_OFFSETS_PASS 104' "$evidence/hist-08-rain-recipe.log"
run hist-02-rain-onset.log "$godot" --headless --path "$root/game" --script res://tests/drainage_rain_onset_smoke.gd
grep -Fxq "GSA_OTA_HIST02_ORIGINAL_RAIN_ONSET_PASS 11" "$evidence/hist-02-rain-onset.log"
run hist-02-delivery-qc.log "$godot" --headless --path "$root/game" --script res://tests/drainage_delivery_qc_smoke.gd
grep -Fxq 'GSA_OTA_HIST02_DELIVERY_BOUNDARIES_PASS 10' "$evidence/hist-02-delivery-qc.log"
run hist-02-observed-rays.log "$godot" --headless --path "$root/game" --script res://tests/drainage_ray_inventory_smoke.gd
grep -Fxq 'GSA_OTA_HIST02_OBSERVED_RAY_INVENTORY_PASS 12' "$evidence/hist-02-observed-rays.log"
cmp "$root/game/campaign/hist02_practice_layout.json" "$root/game/tests/fixtures/hist-02-drainage-layout/layout.json"
cmp "$root/game/campaign/hist02_practice_passes.json" "$root/game/tests/fixtures/hist-02-two-pass/passes.json"
run hist-02-two-pass-practice.log "$godot" --headless --path "$root/game" --script res://tests/drainage_two_pass_practice_smoke.gd
grep -Fxq 'GSA_OTA_HIST02_TWO_PASS_PRACTICE_PASS 12 36' "$evidence/hist-02-two-pass-practice.log"
grep -Fxq 'GSA_OTA_HIST02_PRACTICE_RECIPE_PASS 3 4' "$evidence/hist-02-two-pass-practice.log"
run hist-02-two-pass-keyboard.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/drainage_two_pass_practice_keyboard_smoke.gd
grep -Fxq 'GSA_OTA_HIST02_DRAINAGE_PRACTICE_KEYBOARD_PASS 12 24' "$evidence/hist-02-two-pass-keyboard.log"
grep -Fxq 'GSA_OTA_HIST02_PRACTICE_RECIPE_KEYBOARD_PASS 3 4' "$evidence/hist-02-two-pass-keyboard.log"
run hist-09-boundary-pair.log "$godot" --headless --path "$root/game" \
  --script res://tests/hist09_boundary_pair_smoke.gd -- "$spec/fixtures/hist-09-boundary-pair/0.1.0"
grep -Fxq 'GSA_OTA_HIST09_BOUNDARY_PAIR_PASS 6' "$evidence/hist-09-boundary-pair.log"
run sidewalk-local-control.log timeout 30s "$godot" --headless --path "$root/game" --script res://tests/sidewalk_local_control_smoke.gd
run sidewalk-relative-checks.log "$godot" --headless --path "$root/game" --script res://tests/sidewalk_relative_checks_smoke.gd
grep -Fxq "GSA_OTA_HIST03_RELATIVE_PAIR_METRIC_PASS 5" "$evidence/sidewalk-relative-checks.log"
grep -Fxq 'GSA_OTA_SIDEWALK_LOCAL_CONTROL_PASS 8' "$evidence/sidewalk-local-control.log"
grep -Fxq 'GSA_OTA_HIST09_SERRA_PRACTICE_PASS' "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_HIST09_STATION_PRACTICE_PASS' "$evidence/story-briefing.log"
grep -Fxq "GSA_OTA_HIST09_ORIGINAL_LAYOUT_PRACTICE_PASS" "$evidence/story-briefing.log"
grep -Fxq "GSA_OTA_HIST09_RAW_OFFICE_PRACTICE_PASS" "$evidence/story-briefing.log"
grep -Fxq 'GSA_OTA_HIST09_STORY_TITLE_PASS' "$evidence/story-briefing.log"
grep -Fxq GSA_OTA_HIST01_CONTROL_LESSON_PASS "$evidence/story-briefing.log"
run hist-01-recon.log "$godot" --headless --fixed-fps 60 --audio-driver Dummy --path "$root/game" --script res://tests/hist_01_recon_smoke.gd
grep -Fxq "GSA_OTA_HIST01_RECON_PASS 20" "$evidence/hist-01-recon.log"
run hist-01-scout-scope.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_scout_map_smoke.gd
grep -Fxq GSA_OTA_HIST01_SCOUT_DRAW_SCOPE_PASS "$evidence/hist-01-scout-scope.log"
run hist-01-optics.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_camera_smoke.gd
grep -Fxq GSA_OTA_HIST01_OPTICAL_POSE_PASS "$evidence/hist-01-optics.log"
grep -Fxq GSA_OTA_HIST01_PITCH_PROJECTION_PASS "$evidence/hist-01-optics.log"
grep -Fxq GSA_OTA_HIST01_EXACT_RETAKE_ENCODING_PASS "$evidence/hist-01-optics.log"
grep -Fxq 'GSA_OTA_HIST01_ALTERNATING_ENCODING_PASS 2' "$evidence/hist-01-optics.log"
run hist-01-support.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_photo_support_smoke.gd
grep -Fxq GSA_OTA_HIST01_REAL_SUPPORT_GEOMETRY_PASS "$evidence/hist-01-support.log"
run hist-01-live-retake.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_live_retake_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_LIVE_RETAKE_GEOMETRY_PASS 256' "$evidence/hist-01-live-retake.log"
grep -Fxq 'GSA_OTA_SCOUT_RAW_RETAKE_ENCODING_PASS 6' "$evidence/hist-01-live-retake.log"
grep -Fxq GSA_OTA_HIST01_REVIEW_CALIBRATION_PASS "$evidence/hist-01-support.log"
run hist-01-photo-band-reference.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_photo_band_reference.gd
grep -Fxq 'GSA_OTA_SCOUT_BAND_REFERENCE_PASS 12000' "$evidence/hist-01-photo-band-reference.log"
grep -Fxq 'GSA_OTA_SCOUT_CELL_OCCLUSION_EXACT_PASS 288' "$evidence/hist-01-photo-band-reference.log"
grep -Fxq 'GSA_OTA_SCOUT_FACADE_VISIBILITY_EXACT_PASS 288' "$evidence/hist-01-photo-band-reference.log"
grep -Fxq GSA_OTA_SCOUT_BLOCKER_ORDER_PASS "$evidence/hist-01-photo-band-reference.log"
grep -Fxq 'GSA_OTA_SCOUT_PINHOLE_EXACT_PASS 24024' "$evidence/hist-01-photo-band-reference.log"
grep -Fxq GSA_OTA_HIST01_PAVED_SETBACK_PASS "$evidence/hist-01-support.log"
grep -Fxq 'GSA_OTA_HIST01_THREE_VIEW_ENCODING_PASS 3' "$evidence/hist-01-optics.log"
grep -Fxq 'GSA_OTA_HIST01_CAMERA_CAPACITY_PASS 64' "$evidence/hist-01-optics.log"
run live-three-view.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_live_preview_revisit_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_LIVE_THREE_VIEW_PASS 4' "$evidence/live-three-view.log"
run hist-01-custody-write.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_custody_smoke.gd -- --write
grep -Fxq GSA_OTA_HIST01_CUSTODY_WRITE_PASS "$evidence/hist-01-custody-write.log"
run hist-01-custody-restore.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_custody_smoke.gd -- --restore
grep -Fxq GSA_OTA_HIST01_CUSTODY_RESTORE_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_STAGED_PNG_VALIDATION_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq "GSA_OTA_HIST01_STAGED_EXACT_READBACK_PASS 6" "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_REPEAT_PNG_VALIDATION_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_REPEAT_OFFLOAD_BYTES_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_VALIDATED_FIRST_IMAGE_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_BOUNDED_PNG_VALIDATION_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_BOUNDED_OFFLOAD_VALIDATION_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_GALLERY_DECODE_MEMO_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_TWO_COPY_DECODE_MEMO_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq GSA_OTA_HIST01_OFFLOAD_GALLERY_MEMO_PASS "$evidence/hist-01-custody-restore.log"
grep -Fxq "GSA_OTA_HIST01_OFFLOAD_BYTE_PREFIX_PASS 10" "$evidence/hist-01-custody-restore.log"
grep -Fxq "GSA_OTA_HIST01_LARGE_COPY_PREFIX_MEMO_PASS 3" "$evidence/hist-01-custody-restore.log"
grep -Fxq "GSA_OTA_HIST01_CROSS_COPY_PREFIX_PASS 2" "$evidence/hist-01-custody-restore.log"
grep -Fxq "GSA_OTA_HIST01_PARALLEL_HASH_EXACT_PASS 2" "$evidence/hist-01-custody-restore.log"
run hist-01-rgb.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_rgb_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_OPAQUE_RGBA_REDUCTION_PASS 13' "$evidence/hist-01-rgb.log"
grep -Fxq GSA_OTA_HIST01_RGB_CODES_PASS "$evidence/hist-01-rgb.log"
run hist-01-rgb-ordinary-repeat.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_rgb_ordinary_repeat_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_RGB_ORDINARY_REPEAT_PASS 130' "$evidence/hist-01-rgb-ordinary-repeat.log"
mkdir -p "$runtime/retake-rgb/data" "$runtime/retake-rgb/config" "$runtime/retake-rgb/cache" "$runtime/retake-raw/data" "$runtime/retake-raw/config" "$runtime/retake-raw/cache"
run hist-01-retake-rgb.log env XDG_DATA_HOME="$runtime/retake-rgb/data" XDG_CONFIG_HOME="$runtime/retake-rgb/config" XDG_CACHE_HOME="$runtime/retake-rgb/cache" "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_rgb_retake_cache_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_RGB_RETAKE_CACHE_SCOPE_PASS 3 2' "$evidence/hist-01-retake-rgb.log"
run hist-01-retake-raw.log env XDG_DATA_HOME="$runtime/retake-raw/data" XDG_CONFIG_HOME="$runtime/retake-raw/config" XDG_CACHE_HOME="$runtime/retake-raw/cache" "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/hist_01_office_retake_raw_smoke.gd
grep -Fxq 'GSA_OTA_HIST01_OFFICE_RETAKE_RAW_SCOPE_PASS 3' "$evidence/hist-01-retake-raw.log"
mkdir -p "$runtime/recon-visible/data" "$runtime/recon-visible/config" "$runtime/recon-visible/cache"
run recon-visible-pixels.log env XDG_DATA_HOME="$runtime/recon-visible/data" XDG_CONFIG_HOME="$runtime/recon-visible/config" XDG_CACHE_HOME="$runtime/recon-visible/cache" "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/recon_visible_pixels_smoke.gd
grep -Fxq 'GSA_OTA_RECON_VISIBLE_PIXELS_PASS 4 2' "$evidence/recon-visible-pixels.log"
run recon-single-tray.log timeout 45s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/recon_single_tray_smoke.gd
grep -Fxq 'GSA_OTA_RECON_SINGLE_TRAY_PASS 3' "$evidence/recon-single-tray.log"
run photo-tray-cache.log "$godot" --headless --path "$root/game" --script res://tests/photo_tray_cache_smoke.gd
grep -Fxq "GSA_OTA_MASKED_TRAY_SCOPE_PASS 2" "$evidence/photo-tray-cache.log"
grep -Fxq "GSA_OTA_MASKED_TRAY_RETAKE_DECODE_PASS 4" "$evidence/photo-tray-cache.log"
grep -Fxq "GSA_OTA_PHOTO_TRAY_EXACT_PATTERN_PASS 9" "$evidence/photo-tray-cache.log"
grep -Fxq GSA_OTA_PHOTO_TRAY_CACHE_PASS "$evidence/photo-tray-cache.log"
grep -Fxq GSA_OTA_PHOTO_TRAY_RAW_REUSE_PASS "$evidence/photo-tray-cache.log"
grep -Fxq GSA_OTA_PHOTO_TRAY_EXACT_RETAKES_PASS "$evidence/photo-tray-cache.log"
grep -Fxq GSA_OTA_PHOTO_TRAY_MASKED_NEIGHBOR_CACHE_PASS "$evidence/photo-tray-cache.log"
# Exercise the one-allowed-CPU fallback on Linux without changing any
# visual, privacy or custody assertions from the ordinary replay.
if [[ "$(uname -s)" == Linux ]]; then
  single_cpu=$(awk '/^Cpus_allowed_list:/ {split($2,a,/[,-]/); print a[1]; exit}' /proc/self/status)
  [[ "$single_cpu" =~ ^[0-9]+$ ]]
  run photo-tray-single-cpu.log taskset -c "$single_cpu" "$godot" --headless --path "$root/game" \
    --script res://tests/photo_tray_cache_smoke.gd -- --expect-one-cpu
  grep -Fxq GSA_OTA_PHOTO_TRAY_SINGLE_CPU_PASS "$evidence/photo-tray-single-cpu.log"
  grep -Fxq "GSA_OTA_MASKED_TRAY_SCOPE_PASS 2" "$evidence/photo-tray-single-cpu.log"
  grep -Fxq "GSA_OTA_MASKED_TRAY_RETAKE_DECODE_PASS 4" "$evidence/photo-tray-single-cpu.log"
  grep -Fxq "GSA_OTA_PHOTO_TRAY_EXACT_PATTERN_PASS 9" "$evidence/photo-tray-single-cpu.log"
  grep -Fxq GSA_OTA_PHOTO_TRAY_CACHE_PASS "$evidence/photo-tray-single-cpu.log"
  grep -Fxq GSA_OTA_PHOTO_TRAY_RAW_REUSE_PASS "$evidence/photo-tray-single-cpu.log"
  grep -Fxq GSA_OTA_PHOTO_TRAY_EXACT_RETAKES_PASS "$evidence/photo-tray-single-cpu.log"
  grep -Fxq GSA_OTA_PHOTO_TRAY_MASKED_NEIGHBOR_CACHE_PASS "$evidence/photo-tray-single-cpu.log"
fi

run facade-corner-cache.log "$godot" --headless --path "$root/game" --script res://tests/facade_corner_cache_smoke.gd
grep -Fxq 'GSA_OTA_FACADE_CORNER_CACHE_EXACT_PASS 600' "$evidence/facade-corner-cache.log"
run facade-visibility-exact.log "$godot" --headless --path "$root/game" --script res://tests/facade_visibility_exact_smoke.gd
grep -Fxq 'GSA_OTA_FACADE_VISIBILITY_EXACT_PASS 3384 2400' "$evidence/facade-visibility-exact.log"
grep -Fxq 'GSA_OTA_FACADE_STATIONARY_PANEL_EXACT_PASS 4605' "$evidence/facade-visibility-exact.log"
grep -Fxq 'GSA_OTA_FACADE_FIXED_INVERSE_EXACT_PASS 30253' "$evidence/facade-visibility-exact.log"

mkdir -p "$runtime/practice-data"
run practice-delivery.log env XDG_DATA_HOME="$runtime/practice-data" GSA_OTA_PRACTICE_TEST_DATA="$runtime/practice-data" \
  "$godot" --headless --fixed-fps 60 --audio-driver Dummy --path "$root/game" --script res://tests/training_delivery_smoke.gd
grep -Fxq GSA_OTA_PRACTICE_NUMERICAL_PASS "$evidence/practice-delivery.log"
run road-audio-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_road_scrub.gd" -- "$runtime/road_scrub.pcm"
cmp "$root/game/street/road_scrub.pcm" "$runtime/road_scrub.pcm"
run vehicle-atlas-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_vehicle_atlases.gd" -- "$runtime/vehicle_atlases.zst"
cmp "$root/game/street/vehicle_atlases.zst" "$runtime/vehicle_atlases.zst"
run survey-wheel-cover-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_survey_wheel_cover.gd" -- "$runtime/survey_wheel_cover.zst"
cmp "$root/game/street/survey_wheel_cover.zst" "$runtime/survey_wheel_cover.zst"
run face-shell-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_face_shells.gd" -- "$runtime/face_shells.zst"
cmp "$root/game/street/face_shells.zst" "$runtime/face_shells.zst"
run torso-geometry-bank.log "$godot" --headless --fixed-fps 30 --path "$root/game" \
  --script "$root/tools/generate_torso_geometry.gd" -- "$runtime/torso_geometry.zst" --verify-producer
cmp "$root/game/street/torso_geometry.zst" "$runtime/torso_geometry.zst"
run headwear-bank.log "$godot" --headless --fixed-fps 30 --path "$root/game" \
  --script "$root/tools/generate_headwear_samples.gd" -- "$runtime/headwear_samples.zst" --verify-producer
cmp "$root/game/street/headwear_samples.zst" "$runtime/headwear_samples.zst"
run player-cap-wash-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/player_cap_wash_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PLAYER_CAP_WASH_MESH_SCOPE 72' "$evidence/player-cap-wash-framing.log"
grep -Fxq 'GSA_OTA_PLAYER_CAP_WASH_FRAMING_PASS 2' "$evidence/player-cap-wash-framing.log"
run silver-crown-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/silver_crown_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SILVER_CROWN_FRAMING_PASS 2' "$evidence/silver-crown-scope.log"
run eye-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_eye_samples.gd" -- "$runtime/eye_samples.zst"
grep -Fxq 'EYE_BANK 216736 33954' "$evidence/eye-bank.log"
cmp "$root/game/street/eye_samples.zst" "$runtime/eye_samples.zst"
run eye-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/eye_bank_smoke.gd
grep -Fxq 'EYE_BANK_EXACT lids=12 irises=60 fallback=false' "$evidence/eye-bank-smoke.log"
grep -Fxq 'GSA_OTA_EYE_IRIS_APERTURE_PASS 60' "$evidence/eye-bank-smoke.log"
run eye-bank-motion.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/eye_bank_motion.gd
# Full motion digest includes the dock lid vertex colors; the dedicated lid scope
# independently preserves all non-color arrays and all 60 iris poses.
grep -Fxq 'EYE_MOTION 24ea3a20828ae0ddcb26243ab81c66bb045d0eb21ddb936e401a9cca3f5d0667' "$evidence/eye-bank-motion.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/eye-bank.log" "$evidence/eye-bank-smoke.log" "$evidence/eye-bank-motion.log"; then
  exit 1
fi
run face-probe-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_face_probe_index.gd" -- "$runtime/face_probe_index.zst"
grep -Fxq 'PROBE_BANK 792368 28156' "$evidence/face-probe-bank.log"
cmp "$root/game/street/face_probe_index.zst" "$runtime/face_probe_index.zst"
run face-probe-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/face_probe_bank_smoke.gd
grep -Fxq 'FACE_PROBE_BANK_EXACT 15264 initial_live_bytes=785808 fallback=false' "$evidence/face-probe-bank-smoke.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/face-probe-bank.log" "$evidence/face-probe-bank-smoke.log"; then
  exit 1
fi
run lip-pose-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_lip_poses.gd" -- "$runtime/lip_poses.zst"
grep -Fxq 'GSA_OTA_LIP_BANK_GENERATED 21 77748 23445' "$evidence/lip-pose-bank.log"
cmp "$root/game/street/lip_poses.zst" "$runtime/lip_poses.zst"
run lip-pose-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/lip_pose_bank_smoke.gd
grep -Fxq 'GSA_OTA_LIP_BANK_EXACT_PASS 21' "$evidence/lip-pose-bank-smoke.log"
run surveyor-mouth.log "$godot" --headless --path "$root/game" --script res://tests/surveyor_mouth_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SURVEYOR_MOUTH_SCOPE_PASS 21' "$evidence/surveyor-mouth.log"
run older-mouth.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_mouth_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_MOUTH_SCOPE_PASS 4 21' "$evidence/older-mouth.log"
grep -Fxq 'GSA_OTA_OLDER_MOUTH_FRAMING_PASS 2' "$evidence/older-mouth.log"
run surveyor-visor.log "$godot" --headless --path "$root/game" --script res://tests/surveyor_visor_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SURVEYOR_VISOR_SCOPE_PASS 36' "$evidence/surveyor-visor.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/lip-pose-bank.log" "$evidence/lip-pose-bank-smoke.log"; then
  exit 1
fi
run brow-stroke-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_brow_strokes.gd" -- "$runtime/brow_strokes.zst"
grep -Fxq 'GSA_OTA_BROW_STROKE_BANK_GENERATED 6 202872 25809' "$evidence/brow-stroke-bank.log"
cmp "$root/game/street/brow_strokes.zst" "$runtime/brow_strokes.zst"
run arm-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_arm_samples.gd" -- "$runtime/arm_samples.zst"
grep -Eq '^ARM_GENERATE 5 6 202212 15349 [0-9a-f]{64}$' "$evidence/arm-bank.log"
cmp "$root/game/street/arm_samples.zst" "$runtime/arm_samples.zst"
run trouser-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_trouser_samples.gd" -- "$runtime/trouser_samples.zst"
grep -Eq '^TROUSER_GENERATE 7 78548 7833 [a-f0-9]{64}$' "$evidence/trouser-bank.log"
cmp "$root/game/street/trouser_samples.zst" "$runtime/trouser_samples.zst"
run trouser-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/trouser_bank_smoke.gd
grep -Fxq 'GSA_OTA_TROUSER_BANK_EXACT_PASS 7' "$evidence/trouser-bank-smoke.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/trouser-bank.log" "$evidence/trouser-bank-smoke.log"; then
  exit 1
fi
run arm-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/arm_bank_smoke.gd
grep -Fxq 'GSA_OTA_ARM_BANK_EXACT_PASS 11' "$evidence/arm-bank-smoke.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/arm-bank.log" "$evidence/arm-bank-smoke.log"; then
  exit 1
fi
run brow-stroke-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/brow_stroke_bank_smoke.gd
grep -Fxq 'GSA_OTA_BROW_STROKE_BANK_EXACT_PASS 54' "$evidence/brow-stroke-bank-smoke.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/brow-stroke-bank.log" "$evidence/brow-stroke-bank-smoke.log"; then
  exit 1
fi
run torso-atlas-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_torso_atlases.gd" -- "$runtime/torso_atlases.zst"
grep -Fxq 'GSA_OTA_TORSO_BANK_GENERATED 6 221480 72778' "$evidence/torso-atlas-bank.log"
run field-notebook-pouch.log timeout 30s "$godot" --headless --path "$root/game" \
  --script res://tests/field_notebook_pouch_smoke.gd
grep -Fxq 'GSA_OTA_FIELD_NOTEBOOK_POUCH_PASS' "$evidence/field-notebook-pouch.log"
run player-vest-side-drape-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/player_vest_side_drape_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PLAYER_VEST_SIDE_DRAPE_ATLAS_PASS 91' "$evidence/player-vest-side-drape-framing.log"
grep -Fxq 'GSA_OTA_PLAYER_VEST_SIDE_DRAPE_FRAMING_PASS 2' "$evidence/player-vest-side-drape-framing.log"
grep -Fxq 'GSA_OTA_PLAYER_VEST_SIDE_DRAPE_NORMAL_EXIT_PASS' "$evidence/player-vest-side-drape-framing.log"
run player-vest-waist-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/player_vest_waist_finish_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PLAYER_VEST_WAIST_ATLAS_PASS 554' "$evidence/player-vest-waist-framing.log"
grep -Fxq 'GSA_OTA_PLAYER_VEST_WAIST_FRAMING_PASS 2' "$evidence/player-vest-waist-framing.log"
run player-vest-binding-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/player_vest_binding_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PLAYER_VEST_BINDING_ATLAS_PASS 377' "$evidence/player-vest-binding-framing.log"
grep -Fxq 'GSA_OTA_PLAYER_VEST_BINDING_FRAMING_PASS 2' "$evidence/player-vest-binding-framing.log"

cmp "$root/game/street/torso_atlases.zst" "$runtime/torso_atlases.zst"
run torso-atlas-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/torso_atlas_bank_smoke.gd
grep -Fxq 'GSA_OTA_TORSO_BANK_EXACT_PASS 6' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq GSA_OTA_FIELD_VEST_ZIP_FACING_PASS "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq GSA_OTA_FIELD_VEST_REAR_TRIM_PASS "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_QUILTED_BAFFLE_LOFT_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_QUILTED_POCKET_WELTS_PASS 2' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_TRACK_NYLON_YOKE_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_DOCK_APRON_FOLD_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_DOCK_APRON_BIB_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_DOCK_CANVAS_BIB_PASS' "$evidence/torso-atlas-bank-smoke.log"
run dock-strap-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_strap_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_STRAP_SCOPE_PASS 226' "$evidence/dock-strap-scope.log"
grep -Fxq 'GSA_OTA_DOCK_STRAP_FRAMING_PASS 2' "$evidence/dock-strap-scope.log"
run dock-pocket-loft.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_pocket_loft_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_POCKET_LOFT_SCOPE_PASS 68' "$evidence/dock-pocket-loft.log"
grep -Fxq 'GSA_OTA_DOCK_POCKET_LOFT_FRAMING_PASS 2' "$evidence/dock-pocket-loft.log"
run field-tool-pocket.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/field_tool_pocket_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_FIELD_TOOL_POCKET_SCOPE_PASS 173' "$evidence/field-tool-pocket.log"
grep -Fxq 'GSA_OTA_FIELD_TOOL_POCKET_FRAMING_PASS 2' "$evidence/field-tool-pocket.log"
run matte-knit-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/matte_knit_walk_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_MATTE_KNIT_SCOPE_PASS 48' "$evidence/matte-knit-scope.log"
grep -Fxq 'GSA_OTA_MATTE_KNIT_FRAMING_PASS 2' "$evidence/matte-knit-scope.log"
run dock-jaw-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_jaw_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_JAW_SCOPE_PASS 36' "$evidence/dock-jaw-scope.log"
grep -Fxq 'GSA_OTA_DOCK_JAW_FRAMING_PASS 2' "$evidence/dock-jaw-scope.log"
run dock-midface-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_midface_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_MIDFACE_SCOPE_PASS 28' "$evidence/dock-midface-scope.log"
grep -Fxq 'GSA_OTA_DOCK_MIDFACE_FRAMING_PASS 2' "$evidence/dock-midface-scope.log"
run dock-lid-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_lid_shading_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_LID_SHADE_SCOPE_PASS 52' "$evidence/dock-lid-scope.log"
grep -Fxq 'GSA_OTA_DOCK_LID_SHADE_FRAMING_PASS 2' "$evidence/dock-lid-scope.log"
run dock-ear-pigment-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_ear_pigment_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_EAR_PIGMENT_SCOPE_PASS 38' "$evidence/dock-ear-pigment-scope.log"
grep -Fxq 'GSA_OTA_DOCK_EAR_PIGMENT_FRAMING_PASS 2' "$evidence/dock-ear-pigment-scope.log"
run dock-glove-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_glove_smoke.gd
grep -Fxq 'GSA_OTA_DOCK_GLOVE_SCOPE_PASS 164 164' "$evidence/dock-glove-framing.log"
grep -Fxq 'GSA_OTA_DOCK_GLOVE_FRAMING_PASS 2' "$evidence/dock-glove-framing.log"
run work-hand-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/work_hand_smoke.gd
grep -Fxq 'GSA_OTA_WORK_HAND_SCOPE_PASS 215 215' "$evidence/work-hand-framing.log"
grep -Fxq 'GSA_OTA_WORK_HAND_FRAMING_PASS 2' "$evidence/work-hand-framing.log"
grep -Fxq 'GSA_OTA_WORK_HAND_NORMAL_EXIT_PASS' "$evidence/work-hand-framing.log"
run track-hand-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_hand_smoke.gd
grep -Fxq 'GSA_OTA_TRACK_HAND_SCOPE_PASS 206 206' "$evidence/track-hand-framing.log"
grep -Fxq 'GSA_OTA_TRACK_HAND_FRAMING_PASS 2' "$evidence/track-hand-framing.log"
grep -Fxq 'GSA_OTA_TRACK_HAND_NORMAL_EXIT_PASS' "$evidence/track-hand-framing.log"
run commuter-hand-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_hand_smoke.gd
grep -Fxq 'GSA_OTA_COMMUTER_HAND_SCOPE_PASS 206 206' "$evidence/commuter-hand-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_HAND_FRAMING_PASS 2' "$evidence/commuter-hand-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_HAND_NORMAL_EXIT_PASS' "$evidence/commuter-hand-framing.log"
run quilt-hand-curve-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_hand_curve_smoke.gd
grep -Fxq 'GSA_OTA_QUILT_HAND_CURVE_SCOPE_PASS 237 237' "$evidence/quilt-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_QUILT_HAND_CURVE_FRAMING_PASS 2' "$evidence/quilt-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_QUILT_HAND_CURVE_NORMAL_EXIT_PASS' "$evidence/quilt-hand-curve-framing.log"
run track-hand-curve-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_hand_curve_smoke.gd
grep -Fxq 'GSA_OTA_TRACK_HAND_CURVE_SCOPE_PASS 237 237' "$evidence/track-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_TRACK_HAND_CURVE_FRAMING_PASS 2' "$evidence/track-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_TRACK_HAND_CURVE_NORMAL_EXIT_PASS' "$evidence/track-hand-curve-framing.log"
run commuter-hand-curve-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_hand_curve_smoke.gd
grep -Fxq 'GSA_OTA_COMMUTER_HAND_CURVE_SCOPE_PASS 237 237' "$evidence/commuter-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_HAND_CURVE_FRAMING_PASS 2' "$evidence/commuter-hand-curve-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_HAND_CURVE_NORMAL_EXIT_PASS' "$evidence/commuter-hand-curve-framing.log"
run commuter-midface-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_midface_smoke.gd -- --census-only
run commuter-lenses-scope.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_glasses_lenses_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMMUTER_GLASSES_LENSES_SCOPE_PASS 16' "$evidence/commuter-lenses-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_GLASSES_LENSES_FRAMING_PASS 2' "$evidence/commuter-lenses-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_MIDFACE_SCOPE_PASS 31' "$evidence/commuter-midface-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_MIDFACE_FRAMING_PASS 2' "$evidence/commuter-midface-scope.log"
run commuter-satchel-crease-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_satchel_crease_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMMUTER_SATCHEL_CREASE_SCOPE_PASS 4' "$evidence/commuter-satchel-crease-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_SATCHEL_CREASE_FRAMING_PASS 2' "$evidence/commuter-satchel-crease-scope.log"
run commuter-bag-clasp-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_bag_clasp_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMMUTER_BAG_CLASP_SCOPE_PASS 140 374' "$evidence/commuter-bag-clasp-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_BAG_CLASP_FRAMING_PASS 2' "$evidence/commuter-bag-clasp-scope.log"
run commuter-sleeve-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_sleeve_smoke.gd
grep -Fxq 'GSA_OTA_COMMUTER_SLEEVE_SCOPE_PASS 42 42' "$evidence/commuter-sleeve-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_SLEEVE_FRAMING_PASS 2' "$evidence/commuter-sleeve-framing.log"
run denim-knee-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/denim_knee_fold_smoke.gd
grep -Fxq 'GSA_OTA_DENIM_KNEE_SCOPE_PASS 2' "$evidence/denim-knee-framing.log"
grep -Fxq 'GSA_OTA_DENIM_KNEE_FRAMING_PASS 2' "$evidence/denim-knee-framing.log"
grep -Fxq 'GSA_OTA_DENIM_KNEE_NORMAL_EXIT_PASS' "$evidence/denim-knee-framing.log"
run track-short-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_short_fold_smoke.gd
grep -Fxq 'GSA_OTA_TRACK_SHORT_SCOPE_PASS 2' "$evidence/track-short-framing.log"
grep -Fxq 'GSA_OTA_TRACK_SHORT_FRAMING_PASS 2' "$evidence/track-short-framing.log"
grep -Fxq 'GSA_OTA_TRACK_SHORT_NORMAL_EXIT_PASS' "$evidence/track-short-framing.log"
run commuter-slack-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_slack_fold_smoke.gd
grep -Fxq 'GSA_OTA_COMMUTER_SLACK_SCOPE_PASS 2' "$evidence/commuter-slack-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_SLACK_FRAMING_PASS 2' "$evidence/commuter-slack-framing.log"
run track-midface-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_midface_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_TRACK_MIDFACE_SCOPE_PASS 31' "$evidence/track-midface-scope.log"
grep -Fxq 'GSA_OTA_TRACK_MIDFACE_FRAMING_PASS 2' "$evidence/track-midface-scope.log"
run track-neck-pigment-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_neck_pigment_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_TRACK_NECK_PIGMENT_SCOPE_PASS 120 24' "$evidence/track-neck-pigment-scope.log"
grep -Fxq 'GSA_OTA_TRACK_NECK_PIGMENT_FRAMING_PASS 2' "$evidence/track-neck-pigment-scope.log"
run older-neck-pigment-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_neck_pigment_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_NECK_PIGMENT_SCOPE_PASS 120 24' "$evidence/older-neck-pigment-scope.log"
grep -Fxq 'GSA_OTA_OLDER_NECK_PIGMENT_FRAMING_PASS 2' "$evidence/older-neck-pigment-scope.log"
grep -Fxq 'GSA_OTA_OLDER_NECK_PIGMENT_NORMAL_EXIT_PASS' "$evidence/older-neck-pigment-scope.log"
run older-collar-finish-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_collar_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_COLLAR_FINISH_SCOPE_PASS 24 88' "$evidence/older-collar-finish-scope.log"
grep -Fxq 'GSA_OTA_OLDER_COLLAR_FINISH_FRAMING_PASS 2' "$evidence/older-collar-finish-scope.log"
grep -Fxq 'GSA_OTA_OLDER_COLLAR_FINISH_NORMAL_EXIT_PASS' "$evidence/older-collar-finish-scope.log"
run older-ear-pigment-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_ear_pigment_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_EAR_PIGMENT_SCOPE_PASS 42' "$evidence/older-ear-pigment-scope.log"
grep -Fxq 'GSA_OTA_OLDER_EAR_PIGMENT_FRAMING_PASS 2' "$evidence/older-ear-pigment-scope.log"
grep -Fxq 'GSA_OTA_OLDER_EAR_PIGMENT_NORMAL_EXIT_PASS' "$evidence/older-ear-pigment-scope.log"
run silver-locks-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/silver_locks_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SILVER_LOCKS_SCOPE_PASS 1475' "$evidence/silver-locks-scope.log"
grep -Fxq 'GSA_OTA_SILVER_LOCKS_FRAMING_PASS 2' "$evidence/silver-locks-scope.log"
grep -Fxq 'GSA_OTA_SILVER_LOCKS_NORMAL_EXIT_PASS' "$evidence/silver-locks-scope.log"
run quilt-midface-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_midface_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_QUILT_MIDFACE_SCOPE_PASS 35' "$evidence/quilt-midface-scope.log"
grep -Fxq 'GSA_OTA_QUILT_MIDFACE_FRAMING_PASS 2' "$evidence/quilt-midface-scope.log"
grep -Fxq 'GSA_OTA_QUILT_MIDFACE_NORMAL_EXIT_PASS' "$evidence/quilt-midface-scope.log"
run track-lower-face-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_lower_face_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_TRACK_LOWER_FACE_SCOPE_PASS 18' "$evidence/track-lower-face-scope.log"
grep -Fxq 'GSA_OTA_TRACK_LOWER_FACE_FRAMING_PASS 2' "$evidence/track-lower-face-scope.log"
grep -Fxq 'GSA_OTA_TRACK_LOWER_FACE_NORMAL_EXIT_PASS' "$evidence/track-lower-face-scope.log"
run commuter-lower-face-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_lower_face_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMMUTER_LOWER_FACE_SCOPE_PASS 18' "$evidence/commuter-lower-face-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_LOWER_FACE_FRAMING_PASS 2' "$evidence/commuter-lower-face-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_LOWER_FACE_NORMAL_EXIT_PASS' "$evidence/commuter-lower-face-scope.log"
run quilt-lower-face-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_lower_face_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_QUILT_LOWER_FACE_SCOPE_PASS 18' "$evidence/quilt-lower-face-scope.log"
grep -Fxq 'GSA_OTA_QUILT_LOWER_FACE_FRAMING_PASS 2' "$evidence/quilt-lower-face-scope.log"
run runner-shoe-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/runner_shoe_panels_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_RUNNER_SHOE_SCOPE_PASS [64, 64]' "$evidence/runner-shoe-scope.log"
grep -Fxq 'GSA_OTA_RUNNER_SHOE_FRAMING_PASS 2' "$evidence/runner-shoe-scope.log"
run commuter-loafer-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/commuter_loafer_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMMUTER_LOAFER_SCOPE_PASS [66, 66]' "$evidence/commuter-loafer-scope.log"
grep -Fxq 'GSA_OTA_COMMUTER_LOAFER_FRAMING_PASS 2' "$evidence/commuter-loafer-scope.log"
run dock-boot-finish-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/dock_boot_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_BOOT_FINISH_SCOPE_PASS [66, 66]' "$evidence/dock-boot-finish-scope.log"
grep -Fxq 'GSA_OTA_DOCK_BOOT_FINISH_FRAMING_PASS 2' "$evidence/dock-boot-finish-scope.log"
run work-shoe-finish-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/work_shoe_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_WORK_SHOE_FINISH_SCOPE_PASS [66, 66]' "$evidence/work-shoe-finish-scope.log"
grep -Fxq 'GSA_OTA_WORK_SHOE_FINISH_FRAMING_PASS 2' "$evidence/work-shoe-finish-scope.log"
run quilt-shoe-finish-scope.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_shoe_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_QUILT_SHOE_FINISH_SCOPE_PASS [66, 66]' "$evidence/quilt-shoe-finish-scope.log"
grep -Fxq 'GSA_OTA_QUILT_SHOE_FINISH_FRAMING_PASS 2' "$evidence/quilt-shoe-finish-scope.log"
grep -Fxq 'GSA_OTA_QUILT_SHOE_FINISH_NORMAL_EXIT_PASS' "$evidence/quilt-shoe-finish-scope.log"
run close-crop-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/close_crop_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_CLOSE_CROP_SCOPE_PASS 1903' "$evidence/close-crop-scope.log"
grep -Fxq 'GSA_OTA_CLOSE_CROP_FRAMING_PASS 2' "$evidence/close-crop-scope.log"
run tight-curls-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/tight_curls_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_TIGHT_CURLS_SCOPE_PASS 1723' "$evidence/tight-curls-scope.log"
grep -Fxq 'GSA_OTA_TIGHT_CURLS_FRAMING_PASS 2' "$evidence/tight-curls-scope.log"
run gathered-crown-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/gathered_crown_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_GATHERED_CROWN_SCOPE_PASS 1449' "$evidence/gathered-crown-scope.log"
grep -Fxq 'GSA_OTA_GATHERED_CROWN_FRAMING_PASS 2' "$evidence/gathered-crown-scope.log"
run older-brow-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_brow_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_BROW_SCOPE_PASS 28' "$evidence/older-brow-scope.log"
grep -Fxq 'GSA_OTA_OLDER_BROW_FRAMING_PASS 2' "$evidence/older-brow-scope.log"
run older-lower-face-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_lower_face_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_LOWER_FACE_SCOPE_PASS 26' "$evidence/older-lower-face-scope.log"
grep -Fxq 'GSA_OTA_OLDER_LOWER_FACE_FRAMING_PASS 2' "$evidence/older-lower-face-scope.log"
run older-bridge-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/older_bridge_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_OLDER_BRIDGE_POSES_EXACT' "$evidence/older-bridge-scope.log"
grep -Fxq 'GSA_OTA_OLDER_BRIDGE_SCOPE_PASS 4 10' "$evidence/older-bridge-scope.log"
grep -Fxq 'GSA_OTA_OLDER_BRIDGE_FRAMING_PASS 2' "$evidence/older-bridge-scope.log"
run surveyor-midface-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/surveyor_midface_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SURVEYOR_MIDFACE_SCOPE_PASS 31' "$evidence/surveyor-midface-scope.log"
grep -Fxq 'GSA_OTA_SURVEYOR_MIDFACE_FRAMING_PASS 2' "$evidence/surveyor-midface-scope.log"
run surveyor-jaw-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/surveyor_jaw_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SURVEYOR_JAW_SCOPE_PASS 18' "$evidence/surveyor-jaw-scope.log"
grep -Fxq 'GSA_OTA_SURVEYOR_JAW_FRAMING_PASS 2' "$evidence/surveyor-jaw-scope.log"


grep -Fxq 'GSA_OTA_WORK_JACKET_CREWNECK_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_WORK_COAT_CANVAS_YOKE_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMMUTER_STORM_COLLAR_PASS' "$evidence/torso-atlas-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMMUTER_STORM_YOKE_PASS' "$evidence/torso-atlas-bank-smoke.log"
run walkwear-swatches.log "$godot" --headless --path "$root/game" --script res://tests/walkwear_swatches_smoke.gd
grep -Fxq 'GSA_OTA_WALKWEAR_SWATCHES_EXACT_PASS 9' "$evidence/walkwear-swatches.log"
grep -Fxq 'GSA_OTA_FIELD_SLEEVE_BANK_EXACT_PASS 10' "$evidence/walkwear-swatches.log"
grep -Fxq 'GSA_OTA_FIELD_SLEEVE_FABRIC_PASS' "$evidence/walkwear-swatches.log"
grep -Fxq 'GSA_OTA_QUILT_SLEEVE_BANK_EXACT_PASS 11' "$evidence/walkwear-swatches.log"
grep -Fxq 'GSA_OTA_QUILT_SLEEVE_FABRIC_PASS' "$evidence/walkwear-swatches.log"
run quilt-knit-framing.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_knit_sleeve_smoke.gd
grep -Fxq 'GSA_OTA_QUILT_KNIT_SCOPE_PASS 2' "$evidence/quilt-knit-framing.log"
grep -Fxq 'GSA_OTA_QUILT_KNIT_FRAMING_PASS 2' "$evidence/quilt-knit-framing.log"
run quilt-chino-framing.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/quilt_chino_fold_smoke.gd
grep -Fxq 'GSA_OTA_QUILT_CHINO_SCOPE_PASS 2' "$evidence/quilt-chino-framing.log"
grep -Fxq 'GSA_OTA_QUILT_CHINO_FRAMING_PASS 2' "$evidence/quilt-chino-framing.log"

run field-sleeve-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/field_sleeve_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_FIELD_SLEEVE_SCOPE_PASS 2' "$evidence/field-sleeve-scope.log"
grep -Fxq 'GSA_OTA_FIELD_SLEEVE_FRAMING_PASS 2' "$evidence/field-sleeve-scope.log"
grep -Fxq 'GSA_OTA_FIELD_SLEEVE_AUDIO_DRAIN_PASS 0' "$evidence/field-sleeve-scope.log"
run field-shoulder-join-scope.log timeout -k 5s 80s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/field_shoulder_join_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_FIELD_SHOULDER_JOIN_SCOPE_PASS 2' "$evidence/field-shoulder-join-scope.log"
grep -Fxq 'GSA_OTA_FIELD_SHOULDER_JOIN_FRAMING_PASS 2' "$evidence/field-shoulder-join-scope.log"
grep -Fxq 'GSA_OTA_FIELD_SHOULDER_JOIN_AUDIO_DRAIN_PASS 0' "$evidence/field-shoulder-join-scope.log"
grep -Fxq 'GSA_OTA_FIELD_SHOULDER_JOIN_NORMAL_EXIT_PASS' "$evidence/field-shoulder-join-scope.log"

grep -Fxq GSA_OTA_WORK_DENIM_BREAK_PASS "$evidence/walkwear-swatches.log"
grep -Fxq GSA_OTA_WORK_COAT_CANVAS_SLEEVE_PASS "$evidence/walkwear-swatches.log"
grep -Fxq GSA_OTA_TRACK_CREW_SOCK_PASS "$evidence/walkwear-swatches.log"
grep -Fxq GSA_OTA_DOCK_CANVAS_KNEE_FOLD_PASS "$evidence/walkwear-swatches.log"
grep -Fxq GSA_OTA_SURVEY_CARGO_GUSSET_PASS "$evidence/walkwear-swatches.log"
run head-detail-samples.log "$godot" --headless --path "$root/game" --script res://tests/head_detail_samples_smoke.gd
grep -Fxq 'GSA_OTA_HEAD_DETAIL_EXACT_PASS 7' "$evidence/head-detail-samples.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/torso-atlas-bank.log" "$evidence/torso-atlas-bank-smoke.log"; then
  exit 1
fi
run frontage-samples-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_frontage_samples.gd" -- "$runtime/frontage_samples.zst"
grep -Fxq GSA_OTA_FRONTAGE_BANK_EXACT_PASS "$evidence/frontage-samples-bank.log"
cmp "$root/game/street/frontage_samples.zst" "$runtime/frontage_samples.zst"
run face-shell-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/face_shell_bank_smoke.gd
grep -Fxq GSA_OTA_FACE_BANK_EXACT_PASS "$evidence/face-shell-bank-smoke.log"
run face-painter-lazy.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/face_painter_lazy_smoke.gd
grep -Fxq 'GSA_OTA_FACE_PAINTER_LAZY_PASS 6' "$evidence/face-painter-lazy.log"
run satchel-sample-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/satchel_sample_exact_smoke.gd
grep -Fxq 'GSA_OTA_SATCHEL_SAMPLE_EXACT_PASS 4' "$evidence/satchel-sample-exact.log"
grep -Fxq 'GSA_OTA_SATCHEL_SAMPLE_NORMAL_EXIT_PASS' "$evidence/satchel-sample-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/satchel-sample-exact.log"; then
  exit 1
fi
fi

if [[ "$shard" != campaign-character ]]; then
run fleet-source-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_fleet_surfaces.gd" -- "$runtime/fleet_surfaces.zst"
grep -Fxq 'GSA_OTA_FLEET_BANK_GENERATED 5 799360 69469' "$evidence/fleet-source-bank.log"
cmp "$root/game/street/fleet_surfaces.zst" "$runtime/fleet_surfaces.zst"
run parked-geometry-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_parked_geometry.gd" -- "$runtime/parked_pickup_samples.zst" "$runtime/parked_panelvan_samples.zst" --verify-producer
grep -Fxq 'GSA_OTA_PARKED_GEOMETRY_GENERATED 2' "$evidence/parked-geometry-bank.log"
cmp "$root/game/street/parked_pickup_samples.zst" "$runtime/parked_pickup_samples.zst"
cmp "$root/game/street/parked_panelvan_samples.zst" "$runtime/parked_panelvan_samples.zst"
run parked-geometry-bank-smoke.log timeout 45s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_geometry_bank_smoke.gd
grep -Fxq 'GSA_OTA_PARKED_GEOMETRY_BANK_EXACT_PASS 2' "$evidence/parked-geometry-bank-smoke.log"
run compact-wheel-silhouette-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_wheel_silhouette_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_WHEEL_CENSUS_PASS 4 10 12 64' "$evidence/compact-wheel-silhouette-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_WHEEL_FRAMING_PASS 2' "$evidence/compact-wheel-silhouette-framing.log"
run sedan-round-wheel-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_round_wheel_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_ROUND_WHEEL_SCOPE_PASS 2 4 10 12 64' "$evidence/sedan-round-wheel-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_ROUND_WHEEL_FRAMING_PASS 2' "$evidence/sedan-round-wheel-framing.log"
run sedan-dished-hub-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_dished_hub_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_DISHED_HUB_SCOPE_PASS 2 48' "$evidence/sedan-dished-hub-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_DISHED_HUB_FRAMING_PASS 2' "$evidence/sedan-dished-hub-framing.log"
run delivery-wheel-silhouette-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_wheel_silhouette_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_WHEEL_CENSUS_PASS 4 10 12 64' "$evidence/delivery-wheel-silhouette-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_WHEEL_FRAMING_PASS 2' "$evidence/delivery-wheel-silhouette-framing.log"
run delivery-dished-hub-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_dished_hub_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_DISHED_HUB_SCOPE_PASS 48' "$evidence/delivery-dished-hub-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_DISHED_HUB_FRAMING_PASS 2' "$evidence/delivery-dished-hub-framing.log"
run wagon-wheel-silhouette-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_wheel_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_WHEEL_SCOPE_PASS 4 10 12 64' "$evidence/wagon-wheel-silhouette-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_WHEEL_FRAMING_PASS 2' "$evidence/wagon-wheel-silhouette-framing.log"
run wagon-dished-hub-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_dished_hub_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_DISHED_HUB_SCOPE_PASS 4 48' "$evidence/wagon-dished-hub-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_DISHED_HUB_FRAMING_PASS 2' "$evidence/wagon-dished-hub-framing.log"
run wagon-front-plate-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_front_plate_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_FRONT_PLATE_SCOPE_PASS 4' "$evidence/wagon-front-plate-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_FRONT_PLATE_FRAMING_PASS 2' "$evidence/wagon-front-plate-framing.log"
run pickup-wheel-silhouette-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_pickup_wheel_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_PICKUP_WHEEL_SCOPE_PASS 4 10 12 64' "$evidence/pickup-wheel-silhouette-framing.log"
grep -Fxq 'GSA_OTA_PARKED_PICKUP_WHEEL_FRAMING_PASS 2' "$evidence/pickup-wheel-silhouette-framing.log"
run pickup-coat-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/pickup_lower_coat_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PICKUP_LOWER_COAT_SCOPE_PASS 114' "$evidence/pickup-coat-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_LOWER_COAT_FRAMING_PASS 2' "$evidence/pickup-coat-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_LOWER_COAT_NORMAL_EXIT_PASS' "$evidence/pickup-coat-framing.log"
run pickup-mirror-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/pickup_mirror_lens_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PICKUP_MIRROR_LENS_SCOPE_PASS 8 40' "$evidence/pickup-mirror-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_MIRROR_LENS_FRAMING_PASS 2' "$evidence/pickup-mirror-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_MIRROR_LENS_NORMAL_EXIT_PASS' "$evidence/pickup-mirror-framing.log"
run panelvan-wheel-silhouette-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_panelvan_wheel_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_PANELVAN_WHEEL_SCOPE_PASS 4 10 12 64' "$evidence/panelvan-wheel-silhouette-framing.log"
grep -Fxq 'GSA_OTA_PARKED_PANELVAN_WHEEL_FRAMING_PASS 2' "$evidence/panelvan-wheel-silhouette-framing.log"
run van-cab-pull-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_van_cab_pull_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_VAN_CAB_PULL_SCOPE_PASS 2 32' "$evidence/van-cab-pull-framing.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_CAB_PULL_FRAMING_PASS 2' "$evidence/van-cab-pull-framing.log"
run sedan-tire-flank.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_tire_flank_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_TIRE_FLANK_SCOPE_PASS 2' "$evidence/sedan-tire-flank.log"
grep -Fxq 'GSA_OTA_SEDAN_TIRE_FLANK_FRAMING_PASS 2' "$evidence/sedan-tire-flank.log"

run fleet-source-bank-smoke.log "$godot" --headless --path "$root/game" --script res://tests/fleet_bank_smoke.gd
grep -Fxq "GSA_OTA_PARKED_WAGON_RADIATOR_FACETS_PASS 2" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq "GSA_OTA_PARKED_WAGON_RADIATOR_RIBS_PASS 26" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq "GSA_OTA_PARKED_WAGON_REAR_WIPER_PASS 4" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq "GSA_OTA_PARKED_WAGON_FRONT_WIPERS_PASS 8" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq "GSA_OTA_PARKED_WAGON_SLIM_PILLAR_PASS 3" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_FLEET_BANK_EXACT_PASS 5' "$evidence/fleet-source-bank-smoke.log"
run compact-exhaust-scope.log "$godot" --headless --path "$root/game" --script res://tests/compact_exhaust_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_COMPACT_EXHAUST_SCOPE_PASS 30' "$evidence/compact-exhaust-scope.log"
run sedan-exhaust-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_exhaust_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_EXHAUST_SCOPE_PASS 30 30' "$evidence/sedan-exhaust-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_EXHAUST_FRAMING_PASS 2' "$evidence/sedan-exhaust-framing.log"
run sedan-heater-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_rear_heater_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_HEATER_SCOPE_PASS 2 2 5' "$evidence/sedan-heater-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_HEATER_FRAMING_PASS 2' "$evidence/sedan-heater-framing.log"
run sedan-shelf-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_parcel_shelf_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_SHELF_SCOPE_PASS 2 2' "$evidence/sedan-shelf-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_SHELF_FRAMING_PASS 2' "$evidence/sedan-shelf-framing.log"
run sedan-amber-rear-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_amber_rear_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_AMBER_REAR_SCOPE_PASS 6 6' "$evidence/sedan-amber-rear-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_AMBER_REAR_FRAMING_PASS 2' "$evidence/sedan-amber-rear-framing.log"
run sedan-front-plate-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_front_plate_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_FRONT_PLATE_SCOPE_PASS 4 2' "$evidence/sedan-front-plate-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_FRONT_PLATE_FRAMING_PASS 2' "$evidence/sedan-front-plate-framing.log"
run sedan-trunk-release-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_trunk_release_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_TRUNK_RELEASE_SCOPE_PASS 4 2' "$evidence/sedan-trunk-release-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_TRUNK_RELEASE_FRAMING_PASS 2' "$evidence/sedan-trunk-release-framing.log"
run sedan-deck-press-framing.log timeout -k 5s 100s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_deck_press_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_DECK_PRESS_SCOPE_PASS 2' "$evidence/sedan-deck-press-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_DECK_PRESS_FRAMING_PASS 2' "$evidence/sedan-deck-press-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_DECK_PRESS_NORMAL_EXIT_PASS' "$evidence/sedan-deck-press-framing.log"
run parked-wagon-lens-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_lens_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_LENS_SCOPE_PASS 4 32' "$evidence/parked-wagon-lens-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_LENS_FRAMING_PASS 2' "$evidence/parked-wagon-lens-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_LENS_NORMAL_EXIT_PASS' "$evidence/parked-wagon-lens-framing.log"
run parked-wagon-intake-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_intake_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_INTAKE_SCOPE_PASS 2 26' "$evidence/parked-wagon-intake-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_INTAKE_FRAMING_PASS 2' "$evidence/parked-wagon-intake-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_INTAKE_NORMAL_EXIT_PASS' "$evidence/parked-wagon-intake-framing.log"
run parked-wagon-rub-strip-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_rub_strip_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_RUB_STRIP_SCOPE_PASS 4 12' "$evidence/parked-wagon-rub-strip-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_RUB_STRIP_FRAMING_PASS 2' "$evidence/parked-wagon-rub-strip-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_RUB_STRIP_NORMAL_EXIT_PASS' "$evidence/parked-wagon-rub-strip-framing.log"
run parked-wagon-grip-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_grip_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_GRIP_SCOPE_PASS 4 24' "$evidence/parked-wagon-grip-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_GRIP_FRAMING_PASS 2' "$evidence/parked-wagon-grip-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_GRIP_NORMAL_EXIT_PASS' "$evidence/parked-wagon-grip-framing.log"
run parked-wagon-mirror-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_wagon_mirror_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PARKED_WAGON_MIRROR_SCOPE_PASS 4 20' "$evidence/parked-wagon-mirror-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_MIRROR_FRAMING_PASS 2' "$evidence/parked-wagon-mirror-framing.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_MIRROR_NORMAL_EXIT_PASS' "$evidence/parked-wagon-mirror-framing.log"
run compact-dished-hub-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/compact_dished_hub_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_DISHED_HUB_SCOPE_PASS 48' "$evidence/compact-dished-hub-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_DISHED_HUB_FRAMING_PASS 2' "$evidence/compact-dished-hub-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_DISHED_HUB_NORMAL_EXIT_PASS' "$evidence/compact-dished-hub-framing.log"
run compact-red-rear-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/compact_red_rear_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_RED_REAR_SCOPE_PASS 7 7' "$evidence/compact-red-rear-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_RED_REAR_FRAMING_PASS 2' "$evidence/compact-red-rear-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_RED_REAR_NORMAL_EXIT_PASS' "$evidence/compact-red-rear-framing.log"
run compact-amber-rear-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/compact_amber_rear_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_AMBER_REAR_SCOPE_PASS 6 6' "$evidence/compact-amber-rear-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_AMBER_REAR_FRAMING_PASS 2' "$evidence/compact-amber-rear-framing.log"
run compact-rear-flank-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_rear_flank_smoke.gd -- --census-only
grep -Fq 'GSA_OTA_COMPACT_REAR_FLANK_SCOPE [12,12,' "$evidence/compact-rear-flank-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_REAR_FLANK_FRAMING_PASS 2' "$evidence/compact-rear-flank-framing.log"
run compact-sill-blend-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_sill_blend_smoke.gd -- --census-only
grep -Fq 'GSA_OTA_COMPACT_SILL_BLEND_SCOPE [9,9,' "$evidence/compact-sill-blend-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_SILL_BLEND_FRAMING_PASS 2' "$evidence/compact-sill-blend-framing.log"
run compact-fuel-seam-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_fuel_seam_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_FUEL_SEAM_SCOPE_PASS 16' "$evidence/compact-fuel-seam-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_FUEL_SEAM_FRAMING_PASS 2' "$evidence/compact-fuel-seam-framing.log"
run compact-bonnet-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_bonnet_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_BONNET_SCOPE_PASS 96 988' "$evidence/compact-bonnet-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_BONNET_FRAMING_PASS 2' "$evidence/compact-bonnet-framing.log"
run compact-front-seal-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_bonnet_smoke.gd -- --census-only --windshield-seal
grep -Fxq 'GSA_OTA_COMPACT_FRONT_SEAL_SCOPE_PASS 6 12' "$evidence/compact-front-seal-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_FRONT_SEAL_FRAMING_PASS 2' "$evidence/compact-front-seal-framing.log"
run compact-front-wipers-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_front_wipers_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_FRONT_WIPERS_SCOPE_PASS 12' "$evidence/compact-front-wipers-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_FRONT_WIPERS_FRAMING_PASS 2' "$evidence/compact-front-wipers-framing.log"
run compact-intake-ribs-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/compact_intake_ribs_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_INTAKE_RIBS_SCOPE_PASS 8' "$evidence/compact-intake-ribs-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_INTAKE_RIBS_FRAMING_PASS 2' "$evidence/compact-intake-ribs-framing.log"
run van-cargo-paint-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/delivery_cargo_paint_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_VAN_CARGO_PAINT_SCOPE_PASS 8 12 1' "$evidence/van-cargo-paint-framing.log"
grep -Fxq 'GSA_OTA_VAN_CARGO_PAINT_FRAMING_PASS 2' "$evidence/van-cargo-paint-framing.log"
run van-side-latch-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/delivery_side_latch_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_VAN_SIDE_LATCH_SCOPE_PASS 18 4' "$evidence/van-side-latch-framing.log"
grep -Fxq 'GSA_OTA_VAN_SIDE_LATCH_FRAMING_PASS 2' "$evidence/van-side-latch-framing.log"
run traffic-driver-volume-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/traffic_driver_volume_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRAFFIC_DRIVER_VOLUME_SCOPE_PASS 48 46' "$evidence/traffic-driver-volume-framing.log"
grep -Fxq 'GSA_OTA_TRAFFIC_DRIVER_PICKUP_ATLAS_EXACT_PASS' "$evidence/traffic-driver-volume-framing.log"
grep -Fxq 'GSA_OTA_TRAFFIC_DRIVER_VOLUME_FRAMING_PASS 2' "$evidence/traffic-driver-volume-framing.log"
run traffic-rearview-mirror-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/traffic_rearview_mirror_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRAFFIC_REARVIEW_MIRROR_SCOPE_PASS 42' "$evidence/traffic-rearview-mirror-framing.log"
grep -Fxq 'GSA_OTA_TRAFFIC_REARVIEW_MIRROR_FRAMING_PASS 2' "$evidence/traffic-rearview-mirror-framing.log"
run compact-bumper-reflectors-scope.log "$godot" --headless --path "$root/game" --script res://tests/compact_bumper_reflectors_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_COMPACT_REFLECTORS_SCOPE_PASS 4' "$evidence/compact-bumper-reflectors-scope.log"
run sedan-grille-louvers-scope.log "$godot" --headless --path "$root/game" --script res://tests/sedan_grille_louvers_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_GRILLE_LOUVERS_SCOPE_PASS 12' "$evidence/sedan-grille-louvers-scope.log"
run sedan-front-weatherseal-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_front_weatherseal_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_FRONT_WEATHERSEAL_SCOPE_PASS 2 6 9' "$evidence/sedan-front-weatherseal-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_FRONT_WEATHERSEAL_FRAMING_PASS 2' "$evidence/sedan-front-weatherseal-framing.log"
run sedan-mirror-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_mirror_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_MIRROR_SCOPE_PASS 2 4 20' "$evidence/sedan-mirror-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_MIRROR_FRAMING_PASS 2' "$evidence/sedan-mirror-framing.log"
grep -Fxq 'GSA_OTA_FLEET_BUILDER_LAZY_PASS 5' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq GSA_OTA_DEPOT_PERIOD_TAXI_PASS "$evidence/fleet-source-bank-smoke.log"
grep -Fxq GSA_OTA_DEPOT_TAXI_FLANK_MARKS_PASS "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_DISH_PASS' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_SATIN_STRIPS_PASS 4' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq "GSA_OTA_PARKED_WAGON_BONNET_PASS 32 additional faces" "$evidence/fleet-source-bank-smoke.log"
grep -Fxq GSA_OTA_PARKED_WAGON_BONNET_NORMALS_PASS "$evidence/fleet-source-bank-smoke.log"
grep -Fxq GSA_OTA_PARKED_WAGON_LAMP_GASKET_PASS "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_SEDAN_BACKLIGHT_SEAL_PASS' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMPACT_CENTER_POST_PASS' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMPACT_ARCH_RETURNS_PASS' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMPACT_ROOF_PRESS_PAINT_PASS 20' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_COMPACT_ROOF_GUTTERS_PASS 4' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_DELIVERY_REAR_PRESS_PASS 24' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_DELIVERY_LOADING_STEP_PASS 4' "$evidence/fleet-source-bank-smoke.log"
grep -Fxq 'GSA_OTA_DELIVERY_CARGO_RAIL_PASS 4' "$evidence/fleet-source-bank-smoke.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/fleet-source-bank.log" "$evidence/fleet-source-bank-smoke.log"; then
  exit 1
fi
run sedan-rear-seal.log "$godot" --headless --path "$root/game" --script res://tests/sedan_rear_seal_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_REAR_SEAL_SCOPE_PASS 2' "$evidence/sedan-rear-seal.log"
run sedan-b-post.log "$godot" --headless --path "$root/game" --script res://tests/sedan_b_post_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_B_POST_SCOPE_PASS 2' "$evidence/sedan-b-post.log"
run sedan-grip.log "$godot" --headless --path "$root/game" --script res://tests/sedan_grip_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_GRIP_SCOPE_PASS 84' "$evidence/sedan-grip.log"
run sedan-rocker.log "$godot" --headless --path "$root/game" --script res://tests/sedan_rocker_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_ROCKER_SCOPE_PASS 2' "$evidence/sedan-rocker.log"
run sedan-rub-profile-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_rub_profile_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_RUB_PROFILE_SCOPE_PASS 2' "$evidence/sedan-rub-profile-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_RUB_PROFILE_FRAMING_PASS 2' "$evidence/sedan-rub-profile-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_RUB_PROFILE_NORMAL_EXIT_PASS' "$evidence/sedan-rub-profile-framing.log"
run taxi-lamp-finish-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/taxi_lamp_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_TAXI_LAMP_FINISH_SCOPE_PASS 30' "$evidence/taxi-lamp-finish-framing.log"
grep -Fxq 'GSA_OTA_TAXI_LAMP_FINISH_FRAMING_PASS 2' "$evidence/taxi-lamp-finish-framing.log"
grep -Fxq 'GSA_OTA_TAXI_LAMP_FINISH_NORMAL_EXIT_PASS' "$evidence/taxi-lamp-finish-framing.log"
run compact-rub-profile-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/compact_rub_profile_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_COMPACT_RUB_PROFILE_SCOPE_PASS 1' "$evidence/compact-rub-profile-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_RUB_PROFILE_FRAMING_PASS 2' "$evidence/compact-rub-profile-framing.log"
grep -Fxq 'GSA_OTA_COMPACT_RUB_PROFILE_NORMAL_EXIT_PASS' "$evidence/compact-rub-profile-framing.log"
run sedan-glass-fluting.log "$godot" --headless --path "$root/game" --script res://tests/sedan_glass_fluting_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_SEDAN_GLASS_FLUTING_SCOPE_PASS 16 16' "$evidence/sedan-glass-fluting.log"
run sedan-bumper-band-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/sedan_bumper_band_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SEDAN_BUMPER_BAND_SCOPE_PASS 60 2' "$evidence/sedan-bumper-band-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_BUMPER_BAND_FRAMING_PASS 2' "$evidence/sedan-bumper-band-framing.log"
grep -Fxq 'GSA_OTA_SEDAN_BUMPER_BAND_NORMAL_EXIT_PASS' "$evidence/sedan-bumper-band-framing.log"
run delivery-grille-slats.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_grille_slats_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_GRILLE_SLATS_SCOPE_PASS 6' "$evidence/delivery-grille-slats.log"
grep -Fxq 'GSA_OTA_DELIVERY_GRILLE_SLATS_FRAMING_PASS 2' "$evidence/delivery-grille-slats.log"
run delivery-front-plate.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_front_plate_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_FRONT_PLATE_SCOPE_PASS 4' "$evidence/delivery-front-plate.log"
grep -Fxq 'GSA_OTA_DELIVERY_FRONT_PLATE_FRAMING_PASS 2' "$evidence/delivery-front-plate.log"
run delivery-lens-optics.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_lens_optics_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_LENS_OPTICS_SCOPE_PASS 8' "$evidence/delivery-lens-optics.log"
grep -Fxq 'GSA_OTA_DELIVERY_LENS_OPTICS_FRAMING_PASS 2' "$evidence/delivery-lens-optics.log"
run delivery-utility-mirror.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_utility_mirror_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_UTILITY_MIRROR_SCOPE_PASS 20 36' "$evidence/delivery-utility-mirror.log"
grep -Fxq 'GSA_OTA_DELIVERY_UTILITY_MIRROR_FRAMING_PASS 2' "$evidence/delivery-utility-mirror.log"
run fleet-surface-cache.log "$godot" --headless --path "$root/game" --script res://tests/fleet_surface_cache_smoke.gd
grep -Fxq GSA_OTA_EXACT_FLEET_SURFACE_CACHE_PASS "$evidence/fleet-surface-cache.log"
run delivery-indicator.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/delivery_indicator_smoke.gd
grep -Fq GSA_OTA_DELIVERY_INDICATOR_PASS "$evidence/delivery-indicator.log"
grep -Fq GSA_OTA_COMPACT_INDICATOR_PASS "$evidence/delivery-indicator.log"
grep -Fq GSA_OTA_SEDAN_INDICATOR_PASS "$evidence/delivery-indicator.log"
run face-skin-probe.log "$godot" --headless --path "$root/game" --script res://tests/face_skin_probe_smoke.gd
grep -Fxq GSA_OTA_FACE_SKIN_PROBE_PASS "$evidence/face-skin-probe.log"
grep -Fxq GSA_OTA_DOCK_STUBBLE_PATCH_EXACT "$evidence/face-skin-probe.log"
run face-ribbon.log "$godot" --headless --path "$root/game" --script res://tests/face_ribbon_smoke.gd
grep -Fxq 'GSA_OTA_FACE_RIBBON_EXACT_PASS 144' "$evidence/face-ribbon.log"
run footwear-samples.log "$godot" --headless --path "$root/game" --script res://tests/footwear_samples_smoke.gd
grep -Fxq 'GSA_OTA_FOOTWEAR_SURFACES_EXACT_PASS 36' "$evidence/footwear-samples.log"
run forearm-exact.log "$godot" --headless --path "$root/game" --script res://tests/forearm_exact_smoke.gd
grep -Fxq 'GSA_OTA_EXACT_FOREARM_ARRAYS_PASS 32' "$evidence/forearm-exact.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/forearm-exact.log"; then
  exit 1
fi
run compact-rear-heater.log "$godot" --headless --path "$root/game" --script res://tests/compact_rear_heater_smoke.gd
grep -Fxq 'GSA_OTA_COMPACT_HEATER_SCOPE_PASS 2' "$evidence/compact-rear-heater.log"
run compact-front-plate.log "$godot" --headless --path "$root/game" --script res://tests/compact_front_plate_smoke.gd
grep -Fxq 'GSA_OTA_COMPACT_FRONT_PLATE_SCOPE_PASS 2' "$evidence/compact-front-plate.log"
run delivery-plate-pocket.log "$godot" --headless --path "$root/game" --script res://tests/delivery_plate_pocket_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_DELIVERY_PLATE_SCOPE_PASS 938 10' "$evidence/delivery-plate-pocket.log"
run delivery-amber-scope.log "$godot" --headless --path "$root/game" --script res://tests/delivery_amber_lens_smoke.gd -- --geometry-only
grep -Fxq 'GSA_OTA_DELIVERY_AMBER_SCOPE_PASS 24' "$evidence/delivery-amber-scope.log"
run delivery-amber-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_amber_lens_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_AMBER_FRAMING_PASS 2' "$evidence/delivery-amber-framing.log"
run delivery-latch-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_latch_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_LATCH_SCOPE_PASS 12' "$evidence/delivery-latch-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_LATCH_NORMAL_EXIT_PASS' "$evidence/delivery-latch-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_LATCH_FRAMING_PASS 2' "$evidence/delivery-latch-framing.log"
run delivery-hinge-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_hinge_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_HINGE_SCOPE_PASS 48 4' "$evidence/delivery-hinge-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_HINGE_FRAMING_PASS 2' "$evidence/delivery-hinge-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_HINGE_NORMAL_EXIT_PASS' "$evidence/delivery-hinge-framing.log"
run delivery-flap-framing.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/delivery_flap_finish_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DELIVERY_FLAP_SCOPE_PASS 48' "$evidence/delivery-flap-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_FLAP_FRAMING_PASS 2' "$evidence/delivery-flap-framing.log"
grep -Fxq 'GSA_OTA_DELIVERY_FLAP_NORMAL_EXIT_PASS' "$evidence/delivery-flap-framing.log"
run trouser-uv.log "$godot" --headless --path "$root/game" --script res://tests/trouser_uv_smoke.gd
grep -Fxq 'GSA_OTA_EXACT_MIRRORED_TROUSERS_PASS 18' "$evidence/trouser-uv.log"
"$python" "$spec/tools/check_camera.py"
revision=$(git -C "$root" rev-parse HEAD)
rm -f "$evidence/camera-results.json"
run camera.log "$godot" --headless --path "$root/game" --script res://science/camera_conformance.gd -- \
  "$spec/fixtures/mms-camera/0.2.0/inputs.json" "$evidence/camera-results.json" "$revision"
"$python" "$spec/tools/check_camera.py" --results "$evidence/camera-results.json"
run camera-acute-parallax.log "$godot" --headless --path "$root/game" --script res://tests/camera_acute_parallax_smoke.gd
grep -Fxq 'GSA_OTA_CAMERA_ACUTE_PARALLAX_PASS 4' "$evidence/camera-acute-parallax.log"
run facade-unit-reuse.log timeout -k 5s 60s "$godot" --headless --path "$root/game" --script res://tests/facade_unit_reuse_smoke.gd
grep -Fxq 'GSA_OTA_FACADE_UNIT_REUSE_EXACT_PASS 4812 120' "$evidence/facade-unit-reuse.log"
grep -Fxq 'GSA_OTA_FACADE_ORIGIN_PAIR_SCREEN_PASS 18' "$evidence/facade-unit-reuse.log"
grep -Fxq 'GSA_OTA_TRIANGULATE_SCALAR_EXACT_PASS 7149' "$evidence/facade-unit-reuse.log"
"$python" "$spec/tools/check_facade.py"
facade="$spec/fixtures/mms-facade/0.3.0"
rm -f "$evidence/facade-results.json"
run facade.log "$godot" --headless --path "$root/game" --script res://science/facade_conformance.gd -- \
  "$facade/inputs.json" "$facade/evaluation.json" "$evidence/facade-results.json" "$revision"
"$python" "$spec/tools/check_facade.py" --results "$evidence/facade-results.json"
"$python" "$spec/tools/check_progression.py"
progression="$spec/fixtures/hist-01-progression/0.1.0"
rm -f "$evidence/progression-results.json"
run progression.log "$godot" --headless --path "$root/game" --script res://tests/hist_01_replay.gd -- \
  "$progression/inputs.json" "$evidence/progression-results.json" "$revision" "$runtime/story-slots"
"$python" "$spec/tools/check_progression.py" --results "$evidence/progression-results.json"
run hist-01-assignment-start.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_assignment_start_smoke.gd
grep -Fxq GSA_OTA_HIST01_ASSIGNMENT_START_PASS "$evidence/hist-01-assignment-start.log"
run hist-01-assignment-capture.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_assignment_capture_smoke.gd
grep -Fxq GSA_OTA_HIST01_ASSIGNMENT_CAPTURE_PASS "$evidence/hist-01-assignment-capture.log"
run hist-01-pending-batch.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_pending_batch_smoke.gd
grep -Fxq GSA_OTA_HIST01_PENDING_BATCH_PASS "$evidence/hist-01-pending-batch.log"
run hist-01-assigned-commit.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_assigned_commit_smoke.gd
grep -Fxq GSA_OTA_HIST01_ASSIGNED_COMMIT_PASS "$evidence/hist-01-assigned-commit.log"
grep -Fxq "GSA_OTA_HIST01_ASSIGNED_STAGE_BYTES_PASS 8" "$evidence/hist-01-assigned-commit.log"
run hist-01-lifecycle-proof.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_lifecycle_proof_smoke.gd
grep -Fxq GSA_OTA_HIST01_LIFECYCLE_PROOF_PASS "$evidence/hist-01-lifecycle-proof.log"
run hist-01-lifecycle-capture.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_lifecycle_capture_smoke.gd
grep -Fxq GSA_OTA_HIST01_LIFECYCLE_CAPTURE_PASS "$evidence/hist-01-lifecycle-capture.log"
run hist-01-assigned-codec.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_assigned_codec_smoke.gd
grep -Fxq GSA_OTA_HIST01_ASSIGNED_CODEC_PASS "$evidence/hist-01-assigned-codec.log"
grep -Fxq "GSA_OTA_HIST01_ASSIGNED_DISTINCT_VALIDATION_PASS 16" "$evidence/hist-01-assigned-codec.log"
grep -Fxq "GSA_OTA_HIST01_ASSIGNED_RIGID_POSE_PASS 18" "$evidence/hist-01-assigned-codec.log"
run hist-01-lifecycle-two-batch.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_lifecycle_two_batch_smoke.gd
grep -Fxq GSA_OTA_HIST01_LIFECYCLE_TWO_BATCH_PASS "$evidence/hist-01-lifecycle-two-batch.log"
grep -Fxq 'GSA_OTA_HIST01_CURRENT_ASSIGNED_READER_PASS 2' "$evidence/hist-01-lifecycle-two-batch.log"
grep -Fxq 'GSA_OTA_HIST01_CURRENT_ASSIGNED_SET_PASS 12' "$evidence/hist-01-lifecycle-two-batch.log"
mkdir "$runtime/directory-publication"
touch "$runtime/directory-publication/.ota-directory-publish-proof"
run hist-01-directory-publish.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_directory_publish_smoke.gd -- "$runtime/directory-publication"
grep -Fxq GSA_OTA_HIST01_DIRECTORY_PUBLISH_PASS "$evidence/hist-01-directory-publish.log"
run hist-01-lifecycle-staged.log timeout 20s "$godot" --headless --path "$root/game" \
  --script res://tests/hist_01_lifecycle_staged_smoke.gd
grep -Fxq GSA_OTA_HIST01_LIFECYCLE_STAGED_PASS "$evidence/hist-01-lifecycle-staged.log"
export GSA_OTA_TEST_DATA="$XDG_DATA_HOME"
touch "$GSA_OTA_TEST_DATA/.ota-depot-test-marker"
run depot.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/depot_smoke.gd
grep -Fxq 'GSA_OTA_DEPOT_PASS Ordinary' "$evidence/depot.log"
grep -Fxq 'GSA_OTA_DEPOT_PASS Calm' "$evidence/depot.log"
run depot-reopen.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/depot_smoke.gd -- --resume-only
grep -Fxq 'GSA_OTA_DEPOT_REOPENED Ordinary' "$evidence/depot-reopen.log"
grep -Fxq 'GSA_OTA_DEPOT_REOPENED Calm' "$evidence/depot-reopen.log"
run street-occlusion.log timeout 30s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_occlusion_smoke.gd
grep -Fxq 'GSA_OTA_STREET_OCCLUSION_PASS 26' "$evidence/street-occlusion.log"
grep -Fxq 'GSA_OTA_OUTER_STATIC_MESH_REUSE_PASS 4' "$evidence/street-occlusion.log"
run transient-pcm.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/transient_pcm_cache_smoke.gd
grep -Fxq 'GSA_OTA_TRANSIENT_PCM_EXACT_PASS' "$evidence/transient-pcm.log"
run street-grain-bank.log "$godot" --headless --path "$root/game" \
  --script "$root/tools/generate_street_grain.gd" -- "$runtime/street_grain.zst"
grep -Fxq 'GSA_OTA_STREET_GRAIN_BANK_GENERATED 15 245745 83023' "$evidence/street-grain-bank.log"
cmp "$root/game/street/street_grain.zst" "$runtime/street_grain.zst"
run street-material-grain.log "$godot" --headless --path "$root/game" --script res://tests/street_material_grain_smoke.gd
grep -Fxq 'GSA_OTA_STREET_MATERIAL_GRAIN_EXACT_PASS 51' "$evidence/street-material-grain.log"
run street.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_smoke.gd
grep -Fxq GSA_OTA_WORK_JACKET_TURN_RELEASE_PASS "$evidence/street.log"
grep -Fxq GSA_OTA_FIELD_CANVAS_DRAPE_PASS "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_HEAD_HOUSING_PASS' "$evidence/street.log"
grep -Fxq GSA_OTA_SURVEY_CROSSBAR_FINISH_PASS "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_CARGO_TRAY_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_HATCH_WIPER_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_ROOF_SKIN_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_ROOF_ENAMEL_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DOCK_TEE_DRAPE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RUSSET_WORK_JACKET_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DOCK_APRON_WEBBING_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RELAXED_CHINOS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_MIRROR_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_UPHOLSTERY_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_SEAT_CLOTH_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_SEAT_BACKREST_BOLSTERS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_WHEEL_OPENINGS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEY_LOWER_TRIM_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_PLANTED_ENDPOINT_TURNS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_QUILTED_ENDPOINT_GAZE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_PLANTED_RAMP_FOOTFALLS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_COMMUTER_DROP_HEM_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_COMMUTER_SATCHEL_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_COMMUTER_CANVAS_FLAP_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SCULPTED_QUILT_BAFFLES_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_BOUND_QUILT_VEST_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_QUILT_SLATE_KNIT_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SCULPTED_FACE_SHELL_PASS' "$evidence/street.log"
grep -Fxq GSA_OTA_STOCK_FACE_PROBE_LAZY_PASS "$evidence/street.log"
grep -Fxq 'GSA_OTA_DISTINCT_FOOTWEAR_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DISTINCT_TROUSER_PATTERNS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FIELD_CARGO_RELIEF_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SHOULDER_SEAMS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FITTED_WAIST_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_STAGGERED_BLINKS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DRIVER_WHEEL_GRIP_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SEATED_WEIGHT_SHIFT_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SEATED_SURVEYOR_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_PLANTED_JOG_TURN_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEYOR_JOG_ELBOW_FOLLOW_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SURVEYOR_JOG_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_GROUNDED_WEIGHT_SHIFT_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DISTINCT_BODY_BUILDS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_HEADWEAR_SILHOUETTES_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SILVER_NAPE_TAPER_PASS' "$evidence/street.log"
grep -Fxq GSA_OTA_DOCK_KNIT_CUFF_PASS "$evidence/street.log"
grep -Fxq 'GSA_OTA_DOCK_KNIT_CAP_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_WORK_COLLAR_RELIEF_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FIELD_HAIRLINE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_SCULPTED_EAR_SHELLS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_BATCHED_EAR_SHELLS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FIELD_VEST_YOKE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FIELD_CANVAS_VALUE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RELAXED_HANDS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_CONTINUOUS_ARM_CLOTH_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_COMMUTER_SHELL_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_COMMUTER_FOLDED_HOOD_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_WORK_COAT_ONE_CUFF_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_CONTINUOUS_KNEE_CLOTH_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_PLANTED_FOOTFALLS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RESIDENT_SWING_STYLE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RESIDENT_SWING_PITCH_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_NATURAL_RESIDENT_CADENCE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_DOCK_ARM_CLEARANCE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RESIDENT_ELBOW_FOLLOW_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RESIDENT_HEAD_BALANCE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_PEDESTRIAN_GLANCE_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_RESIDENT_GLANCE_SHOULDERS_PASS' "$evidence/street.log"
grep -Fxq 'GSA_OTA_STREET_WALKED' "$evidence/street.log"
grep -Fxq 'GSA_OTA_STREET_DROVE' "$evidence/street.log"
grep -Fxq 'GSA_OTA_FIELD_VEST_HIP_DRAPE_PASS' "$evidence/street.log"
run street-cast-review.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_cast_review.gd
grep -Fxq 'GSA_OTA_LIVE_CAST_REVIEW_PASS' "$evidence/street-cast-review.log"
run street-cast-motion.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_cast_motion.gd
grep -Fxq 'GSA_OTA_LIVE_CAST_MOTION_PASS' "$evidence/street-cast-motion.log"
run vehicle-atlas-lazy.log "$godot" --headless --path "$root/game" --script res://tests/vehicle_atlas_lazy_smoke.gd
grep -Fxq 'GSA_OTA_VEHICLE_ATLAS_LAZY_PASS 4' "$evidence/vehicle-atlas-lazy.log"
run traffic-art.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/traffic_art_smoke.gd
grep -Fxq 'GSA_OTA_TRAFFIC_ART_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_TAIL_TRIM_DEPTH_PASS 4' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_REAR_BUMPER_PRESS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_DOOR_MOULDING_PASS 2' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_COMPACT_STEEL_HUBS_PASS' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_SEDAN_CHARCOAL_HARDTOP_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_HATCH_RELEASE_PASS 4' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_HATCH_LIFTGATE_PASS 2' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_SEDAN_CROWN_PASS "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_SEDAN_COWL_WIPERS_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_EMPTY_GLASS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_PARKED_ESTATE_CARGO_SHELF_PASS' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_ESTATE_ROOF_RAIL_GAP_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_LOWER_CLADDING_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_PARKED_PANEL_VAN_EMPTY_GLASS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_HATCH_MOLDED_BUMPER_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_HATCH_REAR_APRON_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_HATCH_CROWN_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_MOLDED_BUMPER_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_REAR_TREAD_PASS' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_DELIVERY_REAR_GUARDS_PASS "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_DELIVERY_REAR_HINGES_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_GRILLE_RETURN_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_SHORT_CAB_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_BONNET_PRESS_PASS 3' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_DELIVERY_FOLDED_EAVES_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_COWL_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_FRONT_GASKET_PASS 8 faces 12 inside corners' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_UTILITY_TAIL_PASS' "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_DELIVERY_ARCH_RETURN_PASS "$evidence/traffic-art.log"
grep -Fxq GSA_OTA_SEDAN_ARCH_TINTS_PASS "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_REAR_PANELS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_CARGO_PANEL_PAINT_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_DELIVERY_STEEL_RIMS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SKY_CUE_GLASS_ONLY_PASS' "$evidence/traffic-art.log"
test "$(grep -Fxc 'GSA_OTA_ROCKER_DUST_PASS' "$evidence/traffic-art.log")" = 2
test "$(grep -Fxc 'GSA_OTA_HATCH_FRONT_PASS' "$evidence/traffic-art.log")" = 1
grep -Fxq 'GSA_OTA_HATCH_LENS_RELIEF_PASS 4' "$evidence/traffic-art.log"
grep -Fxq "GSA_OTA_HATCH_MIRROR_GLASS_PASS 2" "$evidence/traffic-art.log"
test "$(grep -Fxc 'GSA_OTA_HATCH_STAMPED_INTAKE_PASS' "$evidence/traffic-art.log")" = 1
grep -Fxq 'GSA_OTA_AMBIENT_BRAKE_LAMPS_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_TAIL_PANEL_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_SILL_FINISH_PASS' "$evidence/traffic-art.log"
grep -Fxq 'GSA_OTA_SEDAN_HOOD_PRESS_PASS' "$evidence/traffic-art.log"
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_PAINT_FINISH_PASS' "$evidence/traffic-art.log")" = 2
test "$(grep -Fxc 'GSA_OTA_NEUTRAL_TRAFFIC_ATLAS_PASS' "$evidence/traffic-art.log")" = 2
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_TAIL_CLUSTERS_PASS' "$evidence/traffic-art.log")" -eq 2
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_MIRRORS_PASS' "$evidence/traffic-art.log")" -eq 2
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_SHOULDERS_PASS' "$evidence/traffic-art.log")" -eq 2
grep -Fxq 'GSA_OTA_SEDAN_WRAPPED_BUMPER_PASS' "$evidence/traffic-art.log"
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_CABIN_SKY_BAND_PASS' "$evidence/traffic-art.log")" -eq 2
test "$(grep -Fxc 'GSA_OTA_TRAFFIC_DOOR_PRESSINGS_PASS' "$evidence/traffic-art.log")" -eq 2
run traffic-lean.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/traffic_body_lean_smoke.gd
grep -Fxq 'GSA_OTA_TRAFFIC_CHASSIS_LEAN_PASS' "$evidence/traffic-lean.log"
run traffic-front-steer.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/traffic_front_steer_smoke.gd
grep -Fxq 'GSA_OTA_TRAFFIC_FRONT_STEER_PASS' "$evidence/traffic-front-steer.log"

run traffic-loop.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/traffic_loop_smoke.gd
run vehicle-road-contact.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/vehicle_road_contact_smoke.gd
grep -Fxq 'GSA_OTA_VEHICLE_ROAD_CONTACT_PASS' "$evidence/vehicle-road-contact.log"
grep -Fxq 'GSA_OTA_VEHICLE_ROAD_CONTACT_EXACT_PASS 3507' "$evidence/vehicle-road-contact.log"
run resident-shoe-contact.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/resident_shoe_contact_smoke.gd
grep -Fxq "GSA_OTA_RESIDENT_SHOE_CONTACT_PASS" "$evidence/resident-shoe-contact.log"
grep -Fxq "GSA_OTA_RESIDENT_SHOE_CONTACT_EXACT_PASS 5010" "$evidence/resident-shoe-contact.log"
run swing-upper-body-exact.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/swing_upper_body_exact_smoke.gd
grep -Fxq "GSA_OTA_SWING_UPPER_BODY_EXACT_PASS 3006" "$evidence/swing-upper-body-exact.log"
run route-gait-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/route_gait_exact_smoke.gd
grep -Fxq 'GSA_OTA_ROUTE_GAIT_EXACT_PASS 43680' "$evidence/route-gait-exact.log"
grep -Fxq 'GSA_OTA_ROUTE_GAIT_WALK_EXACT_PASS 3000' "$evidence/route-gait-exact.log"
grep -Fxq 'GSA_OTA_ROUTE_YIELD_EXACT_PASS 121 68' "$evidence/route-gait-exact.log"
grep -Fxq 'GSA_OTA_ROUTE_GAIT_NORMAL_EXIT_READY' "$evidence/route-gait-exact.log"
if grep -Fq 'ObjectDB instances were leaked at exit' "$evidence/route-gait-exact.log"; then
  exit 1
fi

run route-anchor-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/route_anchor_exact_smoke.gd
grep -Fxq 'GSA_OTA_ROUTE_ANCHOR_TARGET_EXACT_PASS 6292' "$evidence/route-anchor-exact.log"
grep -Fxq 'GSA_OTA_ROUTE_ANCHOR_POSE_EXACT_PASS 4235' "$evidence/route-anchor-exact.log"
grep -Fxq 'GSA_OTA_ROUTE_ANCHOR_NORMAL_EXIT_PASS' "$evidence/route-anchor-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/route-anchor-exact.log"; then
  exit 1
fi

run temple-bands-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/temple_bands_exact_smoke.gd
grep -Fxq 'GSA_OTA_TEMPLE_BANDS_EXACT_PASS 30' "$evidence/temple-bands-exact.log"
grep -Fxq 'GSA_OTA_TEMPLE_BANDS_NORMAL_EXIT_PASS' "$evidence/temple-bands-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/temple-bands-exact.log"; then
  exit 1
fi
run neutral-gaze-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/neutral_gaze_exact_smoke.gd
grep -Fxq 'GSA_OTA_NEUTRAL_GAZE_EXACT_PASS 972' "$evidence/neutral-gaze-exact.log"
grep -Fxq 'GSA_OTA_NEUTRAL_GAZE_NORMAL_EXIT_PASS' "$evidence/neutral-gaze-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/neutral-gaze-exact.log"; then
  exit 1
fi
run steering-query-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/steering_query_reuse_smoke.gd
grep -Fxq 'GSA_OTA_STEERING_QUERY_EXACT_PASS 441 113 41' "$evidence/steering-query-exact.log"
grep -Fxq 'GSA_OTA_STEERING_QUERY_NORMAL_EXIT_PASS' "$evidence/steering-query-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/steering-query-exact.log"; then
  exit 1
fi

run sole-query-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/sole_query_reuse_smoke.gd
grep -Fxq 'GSA_OTA_SOLE_QUERY_EXACT_PASS 882 36 30' "$evidence/sole-query-exact.log"
grep -Fxq 'GSA_OTA_SOLE_QUERY_NORMAL_EXIT_PASS' "$evidence/sole-query-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/sole-query-exact.log"; then
  exit 1
fi

run player-camera-clip.log timeout -k 5s 90s "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/player_camera_clip_probe.gd
grep -Fxq 'GSA_OTA_PLAYER_CAMERA_CLIP_SCOPE_PASS 2825 1663 1665 1' "$evidence/player-camera-clip.log"
grep -Fxq 'GSA_OTA_PLAYER_CAMERA_CLIP_NORMAL_EXIT_PASS' "$evidence/player-camera-clip.log"
grep -Fxq 'GSA_OTA_PLAYER_CAMERA_CLIP_RIDING_RESET_PASS' "$evidence/player-camera-clip.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/player-camera-clip.log"; then
  exit 1
fi

run traffic-neutral-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/traffic_neutral_exact_smoke.gd
grep -Fxq 'GSA_OTA_TRAFFIC_NEUTRAL_EXACT_PASS 4320' "$evidence/traffic-neutral-exact.log"
grep -Fxq 'GSA_OTA_TRAFFIC_NEUTRAL_NORMAL_EXIT_PASS' "$evidence/traffic-neutral-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/traffic-neutral-exact.log"; then
  exit 1
fi

run shoulder-fit-duplicate.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/shoulder_fit_duplicate_smoke.gd
grep -Fxq 'GSA_OTA_SHOULDER_DUPLICATE_EXACT_PASS 1024' "$evidence/shoulder-fit-duplicate.log"

run yield-target-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/yield_target_exact_smoke.gd
grep -Fxq 'GSA_OTA_YIELD_TARGET_EXACT_PASS 1920 726 86' "$evidence/yield-target-exact.log"

run street-ray-reuse.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_ray_reuse_smoke.gd
grep -Fxq 'GSA_OTA_STREET_RAY_REUSE_EXACT_PASS 340 40 289 120' "$evidence/street-ray-reuse.log"
grep -Fxq 'GSA_OTA_STREET_RAY_REUSE_NORMAL_EXIT_PASS' "$evidence/street-ray-reuse.log"
run camera-query-reuse.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/camera_query_reuse_smoke.gd
grep -Fxq 'GSA_OTA_CAMERA_QUERY_REUSE_EXACT_PASS 1968 84 46' "$evidence/camera-query-reuse.log"
grep -Fxq 'GSA_OTA_DEFAULT_TRAFFIC_TWO_LOOPS_PASS' "$evidence/traffic-loop.log"
grep -Fxq 'GSA_OTA_DELIVERY_VAN_FASCIA_PASS' "$evidence/traffic-loop.log"
run chase-corner.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/chase_camera_corner_smoke.gd
grep -Fxq 'GSA_OTA_CHASE_CORNER_PASS' "$evidence/chase-corner.log"
run walk-corner.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/walk_camera_corner_smoke.gd
grep -Fxq 'GSA_OTA_WALK_CORNER_PASS' "$evidence/walk-corner.log"
run player-turn-look.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/player_turn_look_smoke.gd
grep -Fxq 'GSA_OTA_PLAYER_TURN_LOOK_PASS' "$evidence/player-turn-look.log"
run player-cap-idle.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/player_cap_idle_smoke.gd
grep -Fxq 'GSA_OTA_PLAYER_CAP_IDLE_PASS' "$evidence/player-cap-idle.log"
run player-settled-lean.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/player_settled_lean_smoke.gd
grep -Fxq GSA_OTA_PLAYER_SETTLED_LEAN_PASS "$evidence/player-settled-lean.log"
run player-easy-arm.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/player_easy_arm_smoke.gd
grep -Fxq 'GSA_OTA_PLAYER_EASY_ARM_PASS' "$evidence/player-easy-arm.log"
run walk-wall-gait.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/walk_wall_gait_smoke.gd
grep -Fxq 'GSA_OTA_WALL_JOG_PASS' "$evidence/walk-wall-gait.log"
grep -Fxq 'GSA_OTA_BLOCKED_CORNER_PLANTED_PASS' "$evidence/walk-wall-gait.log"
run jog-stop.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/jog_stop_smoke.gd
run player-jog-load.log "$godot" --headless --path "$root/game" --script res://tests/player_jog_load_smoke.gd
grep -Fxq 'GSA_OTA_SURVEYOR_JOG_LOAD_PASS' "$evidence/player-jog-load.log"
grep -Fxq 'GSA_OTA_PLANTED_JOG_STOP_PASS' "$evidence/jog-stop.log"
grep -Fxq 'GSA_OTA_JOG_BRAKE_POSE_PASS' "$evidence/jog-stop.log"
run relaxed-walk.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/relaxed_walk_smoke.gd
grep -Fxq 'GSA_OTA_RELAXED_WALK_PASS' "$evidence/relaxed-walk.log"
for view in straight left right; do
  run "reverse-glance-$view.log" "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/reverse_glance_smoke.gd -- "--$view"
  grep -Fxq 'GSA_OTA_REVERSE_DRIVER_GLANCE_PASS' "$evidence/reverse-glance-$view.log"
done
run pace-transition.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/pace_transition_smoke.gd
grep -Fxq 'GSA_OTA_PACE_SOLE_SETTLE_PASS' "$evidence/pace-transition.log"
grep -Fxq 'GSA_OTA_PACE_TRANSITION_PASS' "$evidence/pace-transition.log"
grep -Fxq 'GSA_OTA_PACE_SWING_RELEASE_PASS' "$evidence/pace-transition.log"
run pedestrian-yield.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/pedestrian_yield_smoke.gd
grep -Fxq 'GSA_OTA_PEDESTRIAN_YIELD_PASS' "$evidence/pedestrian-yield.log"
grep -Fxq 'GSA_OTA_DOCK_WAIT_FREE_HAND_PASS' "$evidence/pedestrian-yield.log"
grep -Fxq 'GSA_OTA_TRACK_WAIT_FOREARMS_PASS' "$evidence/pedestrian-yield.log"
run commuter-strap-wait.log "$godot" --headless --fixed-fps 60 --audio-driver Dummy --path "$root/game" --script res://tests/commuter_strap_wait_smoke.gd
grep -Fq GSA_OTA_COMMUTER_STRAP_WAIT_PASS "$evidence/commuter-strap-wait.log"
grep -Fxq GSA_OTA_COMMUTER_FREE_HAND_ACK_PASS "$evidence/commuter-strap-wait.log"
grep -Fxq GSA_OTA_COMMUTER_SATCHEL_REENTRY_PASS "$evidence/commuter-strap-wait.log"
grep -Fxq GSA_OTA_COMMUTER_RETURN_GLANCE_PASS "$evidence/commuter-strap-wait.log"
grep -Fxq 'GSA_OTA_QUILTED_TURN_LEAD_PASS' "$evidence/pedestrian-yield.log"
run quilted-cruise-gaze.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_commuter_review.gd -- --quilted-vest
grep -Fxq "GSA_OTA_QUILTED_CRUISE_GAZE_PASS" "$evidence/quilted-cruise-gaze.log"
grep -Fxq 'GSA_OTA_WAIT_SMILE_PASS' "$evidence/pedestrian-yield.log"
grep -Fxq 'GSA_OTA_DOCK_SIDEWALK_OFFER_PASS' "$evidence/pedestrian-yield.log"
grep -Fxq 'GSA_OTA_DOCK_HEAD_INCLINE_PASS' "$evidence/pedestrian-yield.log"
grep -Fxq 'GSA_OTA_DOCK_TURN_FOLLOW_PASS' "$evidence/pedestrian-yield.log"
test "$(grep -Fxc 'GSA_OTA_WAIT_WEIGHT_SHIFT_PASS' "$evidence/pedestrian-yield.log")" = 2
run pedestrian-yield-30.log "$godot" --headless --fixed-fps 30 --path "$root/game" --script res://tests/pedestrian_yield_smoke.gd
grep -Fxq 'GSA_OTA_PEDESTRIAN_YIELD_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_TRACK_WAIT_FOREARMS_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_QUILTED_TURN_LEAD_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_WAIT_SMILE_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_DOCK_SIDEWALK_OFFER_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_DOCK_HEAD_INCLINE_PASS' "$evidence/pedestrian-yield-30.log"
grep -Fxq 'GSA_OTA_DOCK_TURN_FOLLOW_PASS' "$evidence/pedestrian-yield-30.log"
test "$(grep -Fxc 'GSA_OTA_WAIT_WEIGHT_SHIFT_PASS' "$evidence/pedestrian-yield-30.log")" = 2
run wall-sleeve-clearance.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/wall_sleeve_clearance_smoke.gd
grep -Eq '^GSA_OTA_WALL_SLEEVE_CLEAR_PASS (6[89]|7[0-2])$' "$evidence/wall-sleeve-clearance.log"
run pedestrian-corner.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/pedestrian_corner_smoke.gd
grep -Fxq 'GSA_OTA_TRACK_CORNER_SUPPORT_BLEND_PASS 2' "$evidence/pedestrian-corner.log"
grep -Fxq 'GSA_OTA_RESIDENT_CORNER_PASS' "$evidence/pedestrian-corner.log"
run resident-blink-rhythm.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/resident_blink_rhythm_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_RESIDENT_BLINK_RHYTHM_PASS 5' "$evidence/resident-blink-rhythm.log"
grep -Fxq 'GSA_OTA_RESIDENT_BLINK_FRAMING_PASS 1' "$evidence/resident-blink-rhythm.log"
run track-arm-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_arm_swing_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRACK_ARM_FRAMING_PASS 2' "$evidence/track-arm-framing.log"
run track-pocket-fold-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/track_pocket_fold_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRACK_POCKET_FOLD_ATLAS_PASS 263' "$evidence/track-pocket-fold-framing.log"
grep -Fxq 'GSA_OTA_TRACK_POCKET_FOLD_FRAMING_PASS 2' "$evidence/track-pocket-fold-framing.log"
run work-coat-fold-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/work_coat_blade_fold_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_WORK_COAT_BLADE_FOLD_ATLAS_PASS 572' "$evidence/work-coat-fold-framing.log"
grep -Fxq 'GSA_OTA_WORK_COAT_BLADE_FOLD_FRAMING_PASS 2' "$evidence/work-coat-fold-framing.log"
run work-coat-hem-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/work_coat_hem_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_WORK_COAT_HEM_SCOPE_PASS 15' "$evidence/work-coat-hem-framing.log"
grep -Fxq 'GSA_OTA_WORK_COAT_HEM_OTHER_TORSOS_PASS 5' "$evidence/work-coat-hem-framing.log"
grep -Fxq 'GSA_OTA_WORK_COAT_HEM_FRAMING_PASS 2' "$evidence/work-coat-hem-framing.log"
run track-back-drape-framing.log "$godot" --headless --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --path "$root/game" \
  --script res://tests/track_back_drape_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRACK_BACK_DRAPE_ATLAS_PASS 468' "$evidence/track-back-drape-framing.log"
grep -Fxq 'GSA_OTA_TRACK_BACK_DRAPE_FRAMING_PASS 2' "$evidence/track-back-drape-framing.log"
run commuter-shell-gather-framing.log "$godot" --headless --audio-driver Dummy --resolution 960x540 --fixed-fps 60 --path "$root/game" \
  --script res://tests/commuter_shell_gather_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_COMMUTER_SHELL_GATHER_SCOPE_PASS 5' "$evidence/commuter-shell-gather-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_SHELL_GATHER_ATLAS_PASS 526' "$evidence/commuter-shell-gather-framing.log"
grep -Fxq 'GSA_OTA_COMMUTER_SHELL_GATHER_FRAMING_PASS 2' "$evidence/commuter-shell-gather-framing.log"
run dock-rounded-cuff-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/dock_rounded_cuff_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_DOCK_ROUNDED_CUFF_SCOPE_PASS 216' "$evidence/dock-rounded-cuff-framing.log"
grep -Fxq 'GSA_OTA_DOCK_ROUNDED_CUFF_FRAMING_PASS 2' "$evidence/dock-rounded-cuff-framing.log"
run pony-hairline-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/pony_hairline_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_PONY_HAIRLINE_SCOPE_PASS 126 6' "$evidence/pony-hairline-framing.log"
grep -Fxq 'GSA_OTA_PONY_HAIRLINE_FRAMING_PASS 2' "$evidence/pony-hairline-framing.log"
run dock-rear-drape-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/dock_rear_drape_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_DOCK_REAR_DRAPE_ATLAS_PASS 563' "$evidence/dock-rear-drape-framing.log"
grep -Fxq 'GSA_OTA_DOCK_REAR_DRAPE_FRAMING_PASS 2' "$evidence/dock-rear-drape-framing.log"
run dock-canvas-leg-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/dock_canvas_leg_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_DOCK_CANVAS_LEG_SCOPE_PASS 27' "$evidence/dock-canvas-leg-framing.log"
grep -Fxq 'GSA_OTA_DOCK_CANVAS_LEG_FRAMING_PASS 2' "$evidence/dock-canvas-leg-framing.log"
run track-return-gaze.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/track_return_gaze_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_TRACK_RETURN_GAZE_FRAME_PASS 2' "$evidence/track-return-gaze.log"
grep -Fxq 'GSA_OTA_TRACK_PRIVATE_WAIT_GESTURE_PASS 2' "$evidence/pedestrian-corner.log"
grep -Fxq 'GSA_OTA_RESIDENT_CACHED_ARCS_PASS 1200' "$evidence/pedestrian-corner.log"
grep -Fxq 'GSA_OTA_TRACK_CORNER_BANK_PASS' "$evidence/pedestrian-corner.log"
run commuter-strap-gaze.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_commuter_review.gd
grep -Fxq 'GSA_OTA_COMMUTER_STRAP_GAZE_PASS' "$evidence/commuter-strap-gaze.log"
run ponytail-motion.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/ponytail_motion_smoke.gd
grep -Fxq 'GSA_OTA_FREE_PONYTAIL_PASS' "$evidence/ponytail-motion.log"
grep -Fxq 'GSA_OTA_TIED_HAIR_PIGMENT_SCOPE_PASS 66 100' "$evidence/ponytail-motion.log"
run street-survey.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/street_survey_smoke.gd
run survey-status-layout.log "$godot" --headless --path "$root/game" --script res://tests/survey_status_layout_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_STATUS_LAYOUT_PASS' "$evidence/survey-status-layout.log"
grep -Fxq 'GSA_OTA_SURVEY_COVERAGE_SIBLING_RUN_PASS 96' "$evidence/survey-status-layout.log"
grep -Fxq 'GSA_OTA_STREET_SURVEY_DELIVERED' "$evidence/street-survey.log"
grep -Fxq 'GSA_OTA_SAVED_SHOT_GLANCE_PASS' "$evidence/street-survey.log"
run entry-motion.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/entry_motion_smoke.gd
grep -Fxq 'GSA_OTA_CONTINUOUS_ENTRY_PASS' "$evidence/entry-motion.log"
run survey-rear-art.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_rear_art_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_REAR_ART_PASS' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_HATCH_GLASS_TRACE_PASS' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_CENTER_STOP_LENS_PASS' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_RED_LENS_PIGMENT_PASS 2' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_REAR_STEEL_PASS' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_REAR_GARNISH_LIP_PASS' "$evidence/survey-rear-art.log"
grep -Fxq 'GSA_OTA_SURVEY_HARD_CASE_LID_PASS' "$evidence/survey-rear-art.log"
run survey-cargo-strap-scope.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_cargo_tie_down_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SURVEY_CARGO_TIE_DOWN_SCOPE_PASS 20' "$evidence/survey-cargo-strap-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_CARGO_TEARDOWN_PASS' "$evidence/survey-cargo-strap-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_CARGO_TIE_DOWN_FRAMING_PASS 2' "$evidence/survey-cargo-strap-scope.log"
run survey-door-art.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_door_art_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_DOOR_OUTER_SKIN_PASS' "$evidence/survey-door-art.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2' "$evidence/survey-door-art.log"
run survey-door-pull-scope.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_door_pull_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_DOOR_PULL_SCOPE_PASS 0' "$evidence/survey-door-pull-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_PULL_SCOPE_PASS 1' "$evidence/survey-door-pull-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_OUTER_SKIN_PASS' "$evidence/survey-door-pull-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2' "$evidence/survey-door-pull-scope.log"
run survey-dash-detail-scope.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_dash_detail_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_DASH_DETAIL_SCOPE_PASS 0' "$evidence/survey-dash-detail-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DASH_DETAIL_SCOPE_PASS 1' "$evidence/survey-dash-detail-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DASH_DETAIL_FRAMING_PASS' "$evidence/survey-dash-detail-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2' "$evidence/survey-dash-detail-scope.log"
run survey-seat-bolster-scope.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_seat_bolster_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_SEAT_BOLSTER_SCOPE_PASS 0' "$evidence/survey-seat-bolster-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_SEAT_BOLSTER_SCOPE_PASS 1' "$evidence/survey-seat-bolster-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_SEAT_BOLSTER_FRAMING_PASS' "$evidence/survey-seat-bolster-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2' "$evidence/survey-seat-bolster-scope.log"
run survey-headrest-pad-scope.log "$godot" --headless --audio-driver Dummy --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_headrest_pad_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_HEADREST_PAD_SCOPE_PASS 0' "$evidence/survey-headrest-pad-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_HEADREST_PAD_SCOPE_PASS 1' "$evidence/survey-headrest-pad-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_HEADREST_PAD_FRAMING_PASS' "$evidence/survey-headrest-pad-scope.log"
grep -Fxq 'GSA_OTA_SURVEY_DOOR_AUDIO_DRAIN_PASS 2' "$evidence/survey-headrest-pad-scope.log"
run survey-front-art.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_front_art_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_FRONT_ART_PASS' "$evidence/survey-front-art.log"
grep -Fxq 'GSA_OTA_SURVEY_DASH_FINISH_PASS' "$evidence/survey-front-art.log"
grep -Fxq 'GSA_OTA_SURVEY_GRILLE_RAILS_PASS' "$evidence/survey-front-art.log"
grep -Fxq 'GSA_OTA_SURVEY_BONNET_PASS' "$evidence/survey-front-art.log"
run survey-front-lens.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/survey_front_lens_smoke.gd -- --census-only
grep -Fxq 'GSA_OTA_SURVEY_FRONT_LENS_SCOPE_PASS 6' "$evidence/survey-front-lens.log"
grep -Fxq 'GSA_OTA_SURVEY_FRONT_LENS_FRAMING_PASS 2' "$evidence/survey-front-lens.log"
run depot-pickup.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/depot_pickup_smoke.gd
grep -Fxq 'GSA_OTA_DEPOT_PICKUP_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PICKUP_LAMP_SEALS_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_DEPOT_PICKUP_FENDER_PRESS_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PICKUP_CHEST_CATCHES_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_DEPOT_PICKUP_BONNET_PRESS_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_DEPOT_PICKUP_STAMPED_TAILGATE_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PICKUP_TAILGATE_ENAMEL_PASS 2' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PICKUP_STAMPED_HUB_PASS 4' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_MIRRORS_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_TAIL_STACKS_PASS' "$evidence/depot-pickup.log"
grep -Fxq 'GSA_OTA_PARKED_WAGON_ROOF_SKIN_PASS' "$evidence/depot-pickup.log"
run depot-panelvan.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/depot_panelvan_smoke.gd
grep -Fxq 'GSA_OTA_PARKED_VAN_LENS_TONE_PASS 4' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_DEPOT_PANELVAN_PASS' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_PANELVAN_UTILITY_MIRRORS_PASS 32' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_STEEL_RIMS_PASS' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_LOADING_BUMPER_PASS' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_PARKED_DEPOT_SIDE_MARK_PASS' "$evidence/depot-panelvan.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_CARGO_PRESS_PASS' "$evidence/depot-panelvan.log"
run depot-runabout.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/depot_runabout_smoke.gd
grep -Fxq 'GSA_OTA_DEPOT_RUNABOUT_PASS' "$evidence/depot-runabout.log"
run pickup-rail-framing.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/pickup_bed_rail_smoke.gd
grep -Fxq 'GSA_OTA_PICKUP_BED_RAIL_FRAMING_PASS 2' "$evidence/pickup-rail-framing.log"
run pickup-rear-lens-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/pickup_rear_lens_smoke.gd -- --short-review
grep -Fxq 'GSA_OTA_PICKUP_LENS_SCOPE [6, 6, 6, 6]' "$evidence/pickup-rear-lens-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_LENS_FRAMING_PASS 2' "$evidence/pickup-rear-lens-framing.log"
run pickup-stamp-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" \
  --script res://tests/pickup_tailgate_stamp_smoke.gd -- --short-review
grep -Fxq 'GSA_OTA_PICKUP_STAMP_SCOPE_PASS 8 2' "$evidence/pickup-stamp-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_STAMP_FRAMING_PASS 2' "$evidence/pickup-stamp-framing.log"
run pickup-filler-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/pickup_filler_smoke.gd
grep -Fxq 'GSA_OTA_PICKUP_FILLER_SCOPE_PASS 974 996' "$evidence/pickup-filler-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_FILLER_FRAMING_PASS 2' "$evidence/pickup-filler-framing.log"
run pickup-door-return-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/pickup_door_return_smoke.gd
grep -Fxq 'GSA_OTA_PICKUP_DOOR_RETURN_SCOPE_PASS 1038 1050' "$evidence/pickup-door-return-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_DOOR_RETURN_FRAMING_PASS 2' "$evidence/pickup-door-return-framing.log"
run pickup-plate-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/pickup_plate_smoke.gd -- --short-review
grep -Fxq 'GSA_OTA_PICKUP_PLATE_SCOPE_PASS 996 1050' "$evidence/pickup-plate-framing.log"
grep -Fxq 'GSA_OTA_PICKUP_PLATE_FRAMING_PASS 2' "$evidence/pickup-plate-framing.log"
grep -Fxq 'GSA_OTA_DEPOT_PICKUP_PASS' "$evidence/pickup-rail-framing.log"
run parked-van-satin-framing.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/parked_van_steel_finish_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PARKED_VAN_SATIN_FRAMING_PASS 2' "$evidence/parked-van-satin-framing.log"
run parked-van-mirror-shell-framing.log "$godot" --headless --fixed-fps 60 --resolution 960x540 --path "$root/game" --script res://tests/parked_van_mirror_shell_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PARKED_VAN_MIRROR_SHELL_SCOPE_PASS 12' "$evidence/parked-van-mirror-shell-framing.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_MIRROR_SHELL_FRAMING_PASS 2' "$evidence/parked-van-mirror-shell-framing.log"
run parked-van-roof-press-framing.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/parked_van_roof_press_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_PARKED_VAN_ROOF_PRESS_SCOPE_PASS 2 54 48' "$evidence/parked-van-roof-press-framing.log"
grep -Fxq 'GSA_OTA_PARKED_VAN_ROOF_PRESS_FRAMING_PASS 2' "$evidence/parked-van-roof-press-framing.log"
run parked-van-lens-framing.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/van_rear_lens_smoke.gd -- --framing-only
grep -Fxq 'GSA_OTA_VAN_REAR_LENSES_SCOPE_PASS 24' "$evidence/parked-van-lens-framing.log"
grep -Fxq 'GSA_OTA_VAN_REAR_LENSES_FRAMING_PASS 2' "$evidence/parked-van-lens-framing.log"
grep -Fxq 'GSA_OTA_VAN_REAR_LENSES_AUDIO_DRAIN_PASS 0' "$evidence/parked-van-lens-framing.log"
run survey-road-wheels.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/survey_road_wheel_smoke.gd
grep -Fxq 'GSA_OTA_SURVEY_ROAD_WHEELS_PASS' "$evidence/survey-road-wheels.log"
grep -Fxq GSA_OTA_SURVEY_PRESSED_HUB_PASS "$evidence/survey-road-wheels.log"
grep -Fxq 'GSA_OTA_FRONT_WHEEL_STEER_PASS' "$evidence/survey-road-wheels.log"
run stationary-driver-pose.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/stationary_driver_pose_smoke.gd
grep -Fxq 'GSA_OTA_STATIONARY_DRIVER_POSE_EXACT_PASS 3600' "$evidence/stationary-driver-pose.log"
run seated-euler-exact.log timeout -k 5s 60s "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/seated_euler_exact_smoke.gd
grep -Fxq 'GSA_OTA_SEATED_EULER_EXACT_PASS 3600' "$evidence/seated-euler-exact.log"
grep -Fxq 'GSA_OTA_SEATED_EULER_NORMAL_EXIT_PASS' "$evidence/seated-euler-exact.log"
if grep -Eq '(^|[[:space:]])(SCRIPT |Parse )?ERROR:|ObjectDB instance(s were| was) leaked at exit|RID.*leak' "$evidence/seated-euler-exact.log"; then
  exit 1
fi
run exit-motion.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/exit_motion_smoke.gd
grep -Fxq 'GSA_OTA_CONTINUOUS_EXIT_PASS' "$evidence/exit-motion.log"
grep -Fxq 'GSA_OTA_EXIT_BOTH_DOORS_BLOCKED_PASS' "$evidence/exit-motion.log"
run street-loop.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/drive_loop_smoke.gd
grep -Fxq 'GSA_OTA_STREET_LOOP_COMPLETE' "$evidence/street-loop.log"

# Run the no-teleport survey in its own profile, away from the fixed-viewpoint test.
mkdir -p "$runtime/driven-survey"
touch "$runtime/driven-survey/.ota-depot-test-marker"
export XDG_DATA_HOME="$runtime/driven-survey" GSA_OTA_TEST_DATA="$runtime/driven-survey"
run action-milestone-self-test.log "$godot" --headless --path "$root/game" --script res://tests/drive_survey_smoke.gd -- --action-milestone-self-test
grep -Fxq 'GSA_OTA_ACTION_MILESTONE_WITNESS_PASS' "$evidence/action-milestone-self-test.log"
run driven-survey.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/drive_survey_smoke.gd
run depot-speed-hint.log "$godot" --headless --path "$root/game" --script res://tests/depot_speed_hint_smoke.gd
grep -Fxq GSA_OTA_DEPOT_SPEED_HINT_PASS "$evidence/depot-speed-hint.log"
run depot-route-arrow.log "$godot" --headless --path "$root/game" --script res://tests/depot_route_arrow_smoke.gd
grep -Fxq 'GSA_OTA_DEPOT_ROUTE_ARROW_PASS 8' "$evidence/depot-route-arrow.log"
grep -Fxq GSA_OTA_DRIVEN_SURVEY_DELIVERED "$evidence/driven-survey.log"
grep -Fxq GSA_OTA_DRIVER_FIXED_LOWER_RIG_PASS "$evidence/driven-survey.log"
run driven-survey-reopen.log "$godot" --headless --fixed-fps 60 --path "$root/game" --script res://tests/drive_survey_smoke.gd -- --resume-only
grep -Fxq GSA_OTA_DRIVEN_SURVEY_RESTORED "$evidence/driven-survey-reopen.log"

# Replay the long camera route at the recording cadence as well, so a
# timing-dependent curb or direction-change regression fails without a renderer.
mkdir -p "$runtime/review-survey"
touch "$runtime/review-survey/.ota-depot-test-marker"
export XDG_DATA_HOME="$runtime/review-survey" GSA_OTA_TEST_DATA="$runtime/review-survey"
run review-survey.log "$godot" --headless --fixed-fps 30 --path "$root/game" \
  --script res://tests/drive_survey_smoke.gd -- --review-route
grep -Fxq GSA_OTA_DRIVEN_SURVEY_DELIVERED "$evidence/review-survey.log"
fi

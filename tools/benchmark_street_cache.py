#!/usr/bin/env python3
"""Paired native GL first-draw diagnostic; not a gameplay or GPU FPS test.

The Godot project should already have been imported using the pinned engine.
Run under Xvfb in software mode for reproducible CI comparison, e.g.:
LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a python3 tools/benchmark_street_cache.py --godot godot
"""
import argparse
import json
import os
import re
from pathlib import Path
import statistics
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--godot", default="godot")
parser.add_argument("--project", type=Path, default=ROOT / "game")
parser.add_argument("--script", type=Path, default=ROOT / "tools/benchmark_street_first_draw.gd")
parser.add_argument("--pairs", type=int, default=3, choices=range(1, 7))
args = parser.parse_args()
marker = "GSA_OTA_FIRST_DRAW_PROBE "
if not subprocess.check_output([args.godot, "--version"], text=True).startswith("4.7.2.stable.official.ed1daf0bf"):
    raise SystemExit("Expected pinned Godot 4.7.2")


def run(cache: Path):
    cache.mkdir(parents=True, exist_ok=True)
    # Only the driver cache can persist across paired processes; game saves,
    # Godot user/cache/config and input remain private and independent.
    with tempfile.TemporaryDirectory(prefix="gsa-first-draw-") as directory:
        root = Path(directory)
        for name in ("data", "config", "cache"):
            (root / name).mkdir()
        (root / "data/.ota-depot-test-marker").touch()
        env = dict(os.environ, XDG_DATA_HOME=str(root / "data"),
                   XDG_CONFIG_HOME=str(root / "config"), XDG_CACHE_HOME=str(root / "cache"),
                   MESA_SHADER_CACHE_DIR=str(cache), MESA_SHADER_CACHE_DISABLE="false",
                   MESA_SHADER_CACHE_SHOW_STATS="true")
        # Keep all other renderer flags identical in every arm.
        result = subprocess.run(
            [args.godot, "--display-driver", "x11", "--rendering-method", "gl_compatibility",
             "--audio-driver", "Dummy", "--disable-vsync", "--fixed-fps", "60",
             "--resolution", "960x540", "--path", str(args.project.resolve()),
             "--script", str(args.script.resolve())],
            env=env, text=True, capture_output=True, timeout=90,
        )
        print(result.stdout, end="", flush=True)
        if result.stderr:
            print(result.stderr, end="", flush=True)
        if result.returncode or "ERROR:" in result.stdout + result.stderr:
            raise RuntimeError("Native first-draw probe failed")
        lines = [line for line in result.stdout.splitlines() if line.startswith(marker)]
        if len(lines) != 1:
            raise RuntimeError("Missing isolated first-draw observation")
        row = json.loads(lines[0][len(marker):])
        if not 0 < row["enter_to_ready_us"] <= row["enter_to_draw_us"]:
            raise RuntimeError("Invalid ordered entry phases")
        if row["ready_to_draw_us"] != row["enter_to_draw_us"] - row["enter_to_ready_us"]:
            raise RuntimeError("Inconsistent first-draw interval")
        # Mesa reports counters at process exit. Some drivers do not expose
        # these statistics; keep that absence explicit instead of treating
        # it as zero misses. There may be more than one disk cache.
        stats = re.findall(r"disk shader cache:\s+hits\s*=\s*(\d+),\s*misses\s*=\s*(\d+)",
                           result.stdout + "\n" + result.stderr)
        row["shader_cache_stats"] = (
            {"hits": sum(int(hits) for hits, _ in stats),
             "misses": sum(int(misses) for _, misses in stats)}
            if stats else None
        )
        row["cache_files"] = sum(p.is_file() for p in cache.rglob("*"))
        row["cache_bytes"] = sum(p.stat().st_size for p in cache.rglob("*") if p.is_file())
        return row


pairs = []
for index in range(args.pairs):
    with tempfile.TemporaryDirectory(prefix="gsa-mesa-pair-") as directory:
        cache = Path(directory)
        # Seed only one dedicated driver cache, then cross the measurement
        # order so load/thermal drift is not trivially confounded with warm.
        seeded = run(cache / "warm")
        pair = {}
        order = ("cold", "warm") if index % 2 == 0 else ("warm", "cold")
        for arm in order:
            pair[arm] = run(cache / arm)
        if len({seeded["first_image_sha256"], pair["cold"]["first_image_sha256"],
                pair["warm"]["first_image_sha256"]}) != 1:
            raise RuntimeError("First rendered image differs across cache conditions")
        pair["seed_cache_files"] = seeded["cache_files"]
        pair["seed_cache_bytes"] = seeded["cache_bytes"]
        pair["seed_shader_cache_stats"] = seeded["shader_cache_stats"]
        pair["order"] = list(order)
        pairs.append(pair)
diffs = [p["warm"]["ready_to_draw_us"] - p["cold"]["ready_to_draw_us"] for p in pairs]
cache_stats_observed = all(p["cold"]["shader_cache_stats"] is not None and
                           p["warm"]["shader_cache_stats"] is not None and
                           p["seed_shader_cache_stats"] is not None for p in pairs)
miss_diffs = ([p["warm"]["shader_cache_stats"]["misses"] - p["cold"]["shader_cache_stats"]["misses"]
               for p in pairs] if cache_stats_observed else [])
print("GSA_OTA_FIRST_DRAW_CACHE_RESULT " + json.dumps({
    "pairs": pairs,
    "median_warm_minus_cold_us": statistics.median(diffs),
    "paired_wins": sum(x < 0 for x in diffs),
    "shader_cache_stats_observed": cache_stats_observed,
    "median_warm_minus_cold_shader_misses": statistics.median(miss_diffs) if miss_diffs else None,
    "paired_shader_miss_reductions": sum(x < 0 for x in miss_diffs) if miss_diffs else None,
    "driver_cache_population_observed": all(p["seed_cache_files"] > 0 and p["seed_cache_bytes"] > 0 for p in pairs),
}), flush=True)

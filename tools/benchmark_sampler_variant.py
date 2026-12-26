#!/usr/bin/env python3
"""Compare original and candidate Compatibility sampler modes on one runner.

Fresh isolated Mesa cache and game data for every route. This measures actual
software-rendered first-draw and route phase intervals, not hardware FPS.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import statistics
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--godot", required=True)
parser.add_argument("--baseline", type=Path, required=True)
parser.add_argument("--candidate", type=Path, required=True)
parser.add_argument("--pairs", type=int, default=4, choices=range(2, 7))
args = parser.parse_args()
assert subprocess.check_output([args.godot, "--version"], text=True).startswith("4.7.2.stable.official.ed1daf0bf")
projects = {"base": args.baseline.resolve(), "candidate": args.candidate.resolve()}
marker = "GSA_OTA_NATIVE_ROUTE_PROFILE "


def route(side):
    with tempfile.TemporaryDirectory(prefix="gsa-sampler-route-") as directory:
        root = Path(directory)
        for name in ("data", "config", "cache", "mesa"):
            (root / name).mkdir()
        (root / "data/.ota-depot-test-marker").touch()
        env = dict(os.environ, XDG_DATA_HOME=str(root / "data"),
                   GSA_OTA_TEST_DATA=str(root / "data"),
                   XDG_CONFIG_HOME=str(root / "config"), XDG_CACHE_HOME=str(root / "cache"),
                   MESA_SHADER_CACHE_DIR=str(root / "mesa"), MESA_SHADER_CACHE_DISABLE="false",
                   LIBGL_ALWAYS_SOFTWARE="1")
        run = subprocess.run([args.godot, "--display-driver", "x11",
            "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
            "--disable-vsync", "--fixed-fps", "60", "--resolution", "960x540",
            "--path", str(projects[side]), "--script", "res://tests/drive_survey_smoke.gd",
            "--", "--native-profile"], env=env, text=True, capture_output=True, timeout=230)
        print(run.stdout, end="", flush=True)
        print(run.stderr, end="", flush=True)
        if run.returncode or "ERROR:" in run.stdout + run.stderr or "GSA_OTA_DRIVEN_SURVEY_DELIVERED" not in run.stdout:
            raise RuntimeError("Native route did not deliver")
        rows = [json.loads(line[len(marker):]) for line in run.stdout.splitlines() if line.startswith(marker)]
        if len(rows) != 1:
            raise RuntimeError("Expected exactly one native profile")
        result = rows[0]
        captures = list((root / "data").rglob("depot-quarter-survey.json"))
        if len(captures) != 1:
            raise RuntimeError("Expected one fresh route save")
        saved = json.loads(captures[0].read_text())
        contract = json.loads(saved["contract"])
        times = [observation.pop("time_s") for observation in contract["observations"]]
        if len(times) != 10 or not all(isinstance(t, (int, float)) for t in times) or not contract["settled"]:
            raise RuntimeError("Route observations or settlement changed")
        saved["contract"] = contract
        result["canonical_save_sha256"] = hashlib.sha256(json.dumps(saved, sort_keys=True).encode()).hexdigest()
        result["cache_files"] = sum(p.is_file() for p in (root / "mesa").rglob("*"))
        result["cache_bytes"] = sum(p.stat().st_size for p in (root / "mesa").rglob("*") if p.is_file())
        if result["cache_files"] <= 0 or result["cache_bytes"] <= 0:
            raise RuntimeError("Missing fresh Mesa cache evidence")
        return result


pairs = []
for i in range(args.pairs):
    order = ("base", "candidate") if i % 2 == 0 else ("candidate", "base")
    pair = {side: route(side) for side in order}
    a, b = pair["base"], pair["candidate"]
    for key in ("distance_m", "curb_m", "canonical_save_sha256", "renderer", "video_adapter", "viewport"):
        if a[key] != b[key]:
            raise RuntimeError(f"Route evidence differs: {key}")
    if a["cold_entry"]["boarding_simulated_physics_ticks"] != b["cold_entry"]["boarding_simulated_physics_ticks"]:
        raise RuntimeError("Simulated boarding duration changed")
    pair["order"] = list(order)
    pairs.append(pair)
    print("GSA_OTA_SAMPLER_VARIANT_PAIR " + json.dumps(pair), flush=True)


def delta(fn):
    values = [fn(p["candidate"]) - fn(p["base"]) for p in pairs]
    return {"median_delta_us": statistics.median(values), "wins": sum(v < 0 for v in values), "deltas": values}


summary = {"first_draw": delta(lambda x: x["cold_entry"]["scene_ready_to_first_draw_us"]),
           "enter_to_draw": delta(lambda x: x["cold_entry"]["enter_to_first_street_draw_us"]),
           "drive_p95": delta(lambda x: x["frames"]["drive"]["p95_us"]),
           "survey_p95": delta(lambda x: x["frames"]["survey"]["p95_us"]),
           "input_p95": delta(lambda x: x["frames"]["input"]["p95_us"])}
print("GSA_OTA_SAMPLER_VARIANT_RESULT " + json.dumps({"pairs": len(pairs), "summary": summary}), flush=True)

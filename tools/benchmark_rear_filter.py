#!/usr/bin/env python3
"""Crossed native cold-cache comparison of one exact sampler-family change."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--godot", required=True)
args = parser.parse_args()
godot = str(Path(args.godot).resolve())
if not subprocess.check_output([godot, "--version"], text=True).startswith("4.7.2.stable.official.ed1daf0bf"):
    raise SystemExit("Expected pinned Godot 4.7.2")
candidate = ROOT / "game"
probe = ROOT / "tools/benchmark_street_first_draw.gd"
source = candidate / "street/survey_car.gd"
old = ("\t\tpaint.albedo_texture = _tail_garnish_texture()\n"
       "\t\tpaint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR")
new = ("\t\tpaint.albedo_texture = _tail_garnish_texture()\n"
       "\t\t# The audited garnish is a single-level ImageTexture. Use the\n"
       "\t\t# existing textured vertex-colour finish family; no mip levels\n"
       "\t\t# are created or sampled, and linear base-level filtering remains.\n"
       "\t\tpaint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS")
raw = source.read_bytes()
if raw.count(new.encode()) != 1:
    raise SystemExit("Expected exactly one candidate sampler change")
stock = raw.replace(new.encode(), old.encode())
if hashlib.sha1(b"blob " + str(len(stock)).encode() + b"\0" + stock).hexdigest() != "1e82172d1f1f79e4fed0e8d7eae20e9cb33be835":
    raise SystemExit("Baseline source is not the exact pinned original survey_car.gd")
marker = "GSA_OTA_FIRST_DRAW_PROBE "


def isolated_env(root):
    for name in ("data", "config", "cache", "mesa"):
        (root / name).mkdir(parents=True)
    (root / "data/.ota-depot-test-marker").touch()
    return dict(os.environ, LIBGL_ALWAYS_SOFTWARE="1", XDG_DATA_HOME=str(root/"data"),
                XDG_CONFIG_HOME=str(root/"config"), XDG_CACHE_HOME=str(root/"cache"),
                MESA_SHADER_CACHE_DIR=str(root/"mesa"), MESA_SHADER_CACHE_DISABLE="false",
                MESA_SHADER_CACHE_SHOW_STATS="true")


def run(project, runtime):
    result = subprocess.run([godot, "--display-driver", "x11", "--rendering-method", "gl_compatibility",
        "--audio-driver", "Dummy", "--disable-vsync", "--fixed-fps", "60",
        "--resolution", "960x540", "--path", str(project), "--script", str(probe)],
        env=isolated_env(runtime), capture_output=True, text=True, timeout=90)
    print(result.stdout, end="", flush=True)
    print(result.stderr, end="", flush=True)
    if result.returncode or "ERROR:" in result.stdout+result.stderr:
        raise RuntimeError("Native comparison failed")
    lines = [line for line in result.stdout.splitlines() if line.startswith(marker)]
    if len(lines)!=1:
        raise RuntimeError("Missing first-render evidence")
    row = json.loads(lines[0][len(marker):])
    stats = re.findall(r"disk shader cache:\s+hits\s*=\s*(\d+),\s*misses\s*=\s*(\d+)", result.stdout+"\n"+result.stderr)
    if not stats:
        raise RuntimeError("Mesa cache counters unavailable on the requested software renderer")
    row["shader_hits"] = sum(int(h) for h,_ in stats)
    row["shader_misses"] = sum(int(m) for _,m in stats)
    if not 0 < row["enter_to_ready_us"] <= row["enter_to_draw_us"] or row["ready_to_draw_us"] != row["enter_to_draw_us"]-row["enter_to_ready_us"]:
        raise RuntimeError("Invalid elapsed clock")
    return row


with tempfile.TemporaryDirectory(prefix="gsa-rear-filter-") as tmp:
    root = Path(tmp)
    baseline = root/"baseline"
    shutil.copytree(candidate, baseline, ignore=shutil.ignore_patterns(".godot"))
    (baseline/"street/survey_car.gd").write_bytes(stock)
    imported = subprocess.run([godot,"--headless","--path",str(baseline),"--editor","--import"],
        env=isolated_env(root/"baseline-import"),capture_output=True,text=True,timeout=90)
    if imported.returncode or "ERROR:" in imported.stdout+imported.stderr:
        print(imported.stdout, imported.stderr)
        raise RuntimeError("Baseline import failed")
    pairs=[]
    for i in range(3):
        pair={}
        order=("stock","candidate") if i%2==0 else ("candidate","stock")
        for arm in order:
            pair[arm]=run(baseline if arm=="stock" else candidate,root/f"case-{i}-{arm}")
        if pair["stock"]["first_image_sha256"]!=pair["candidate"]["first_image_sha256"]:
            raise RuntimeError("First Street image changed")
        if pair["stock"]["render_counts"]!=pair["candidate"]["render_counts"]:
            raise RuntimeError("Rendered geometry census changed")
        pair["order"]=order
        pairs.append(pair)
    diffs=[p["candidate"]["ready_to_draw_us"]-p["stock"]["ready_to_draw_us"] for p in pairs]
    misses=[p["candidate"]["shader_misses"]-p["stock"]["shader_misses"] for p in pairs]
    print("GSA_OTA_REAR_FILTER_AB_RESULT "+json.dumps(dict(pairs=pairs,
        median_ready_to_draw_delta_us=statistics.median(diffs),
        median_shader_miss_delta=statistics.median(misses),
        faster_pairs=sum(d<0 for d in diffs),fewer_miss_pairs=sum(d<0 for d in misses))),flush=True)

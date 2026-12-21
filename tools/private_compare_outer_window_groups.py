"""Compare exact paid route and full-frame renders from fixed-clock replay."""
import hashlib
import json
import os
from pathlib import Path
import statistics
import sys

root = Path("evidence")
saved, samples, frames = [], [], []
for i, mode in enumerate(sys.argv[1:]):
    data = json.loads((root / f"save-{i}.json").read_text())
    data["contract"] = json.loads(data["contract"])
    assert data["contract"]["settled"] is True and len(data["contract"]["observations"]) == 10
    for obs in data["contract"]["observations"]:
        assert isinstance(obs.pop("time_s"), (int, float))
    saved.append(data)
    lines = (root / f"run-{i}.log").read_text().splitlines()

    def rows(key):
        return [line.removeprefix(key + " ") for line in lines if line.startswith(key + " ")]

    backend, = map(json.loads, rows("GSA_PRIVATE_RENDER_BACKEND"))
    assert backend["method"] == "gl_compatibility" and backend["display"] != "headless"
    assert backend["size"] == backend["content_size"] == "(960, 540)"
    inventory, = map(json.loads, rows("GSA_PRIVATE_OUTER_WINDOW_INVENTORY"))
    assert inventory["mode"] == mode
    assert inventory["casters"] == sum(inventory["groups"])
    phases = {row["phase"]: row for row in map(json.loads, rows("GSA_PRIVATE_RENDER_PASS_CENSUS"))}
    assert phases["drive"]["interframe_ms"]["n"] >= 1200
    assert phases["first-F"]["interframe_ms"]["n"] >= 2
    assert phases["first-C"]["interframe_ms"]["n"] >= 2
    assert phases["enter-and-board"]["interframe_ms"]["n"] >= 100
    samples.append(dict(run=i, mode=mode, backend=backend, inventory=inventory, phases=phases))
    if os.environ["GSA_OUTER_WINDOW_PROOF"] == "images":
        poses = rows("GSA_PRIVATE_OUTER_WINDOW_FRAME")
        images = {p.stem: hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in sorted((root / "frames" / str(i)).glob("*.png"))}
        expected = {"entry", "first-f", "overview"} | {f"amber-{i}" for i in range(5)} | {f"crossing-{i}" for i in range(3)}
        assert len(poses) == 11 and set(images) == expected
        frames.append(dict(poses=poses, images=images))
assert all(value == saved[0] for value in saved)
assert all((s["inventory"]["casters"], s["inventory"]["triangles"]) ==
           (samples[0]["inventory"]["casters"], samples[0]["inventory"]["triangles"]) for s in samples)
print("GSA_PRIVATE_OUTER_WINDOW_PAID_ROUTE_MATCH", len(samples))
report = dict(samples=samples, frames=frames)
if frames:
    report["exact"] = [
        dict(mode=s["mode"], poses=f["poses"] == frames[0]["poses"],
             image_matches=[k for k, v in f["images"].items() if v == frames[0]["images"][k]])
        for s, f in zip(samples, frames)
    ]
    print("GSA_PRIVATE_OUTER_WINDOW_EXACT_IMAGES", json.dumps(report["exact"]))
else:
    report["warmed_drive"] = {mode: {
        key: {q: statistics.median(s["phases"]["drive"][key][q]
              for s in samples[3:] if s["mode"] == mode)
              for q in ("p50", "p95")}
        for key in ("interframe_ms", "viewport_cpu_ms", "scene_draws", "scene_primitives")}
        for mode in ("stock", "side", "building")}
    print("GSA_PRIVATE_OUTER_WINDOW_TIMING", json.dumps(report["warmed_drive"]))
(root / "comparison.json").write_text(json.dumps(report, indent=2) + "\n")

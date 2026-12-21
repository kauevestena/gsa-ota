"""Read same-host native receipts; no quality changes or release claims."""
import json
from pathlib import Path
import statistics
import sys

base = Path("evidence")
sample = []
states = []
modes = sys.argv[1:]
assert len(modes) == 12
for i, mode in enumerate(modes):
    saved = json.loads((base / f"save-{i}.json").read_text())
    saved["contract"] = json.loads(saved["contract"])
    assert saved["contract"]["settled"] and len(saved["contract"]["observations"]) == 10
    for obs in saved["contract"]["observations"]:
        assert isinstance(obs.pop("time_s"), (int, float))
    states.append(saved)
    lines = (base / f"run-{i}.log").read_text().splitlines()

    def items(prefix):
        return [json.loads(line.removeprefix(prefix + " "))
                for line in lines if line.startswith(prefix + " ")]

    backend, = items("GSA_PRIVATE_RENDER_BACKEND")
    assert backend["method"] == "gl_compatibility" and backend["display"] != "headless"
    assert backend["size"] == backend["content_size"] == "(960, 540)"
    inventory, = items("GSA_PRIVATE_DYNAMIC_SHADOW_GROUPS")
    assert inventory["mode"] == mode and all(v >= 10 for v in inventory["sources"].values())
    assert inventory["disabled"] == (0 if mode == "stock" else inventory["sources"][mode])
    phases = {x["phase"]: x for x in items("GSA_PRIVATE_RENDER_PASS_CENSUS")}
    assert phases["drive"]["interframe_ms"]["n"] == 1574
    assert phases["first-F"]["interframe_ms"]["n"] >= 2 and phases["first-C"]["interframe_ms"]["n"] >= 2
    assert phases["enter-and-board"]["interframe_ms"]["n"] >= 100
    sample.append(dict(run=i,mode=mode,warmup=i<4,backend=backend,inventory=inventory,phases=phases))
assert all(s == states[0] for s in states)
assert all(x["inventory"]["sources"] == sample[0]["inventory"]["sources"] for x in sample)
summary = {mode: {key: {q: statistics.median(x["phases"]["drive"][key][q] for x in sample[4:] if x["mode"] == mode)
                        for q in ["p50","p95"]}
                  for key in ["interframe_ms","viewport_cpu_ms","scene_draws","scene_primitives"]}
           for mode in ["stock","people","vehicles","structures"]}
(base / "attribution.json").write_text(json.dumps(dict(samples=sample,warmed_drive=summary),indent=2) + "\n")
print("GSA_PRIVATE_CASTER_ATTRIBUTION_PAID_MATCH 12")
print("GSA_PRIVATE_CASTER_ATTRIBUTION_TIMING",json.dumps(summary))

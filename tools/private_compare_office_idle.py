"""Read process CPU time normalized by the host clock, not frame count."""
import json
from pathlib import Path
import statistics

root = Path("evidence")
hz = int((root / "clock-ticks.txt").read_text())
assert hz > 0
runs = []
for i in range(3):
    prefix = "GSA_PRIVATE_OFFICE_IDLE_RECEIPT "
    rows = [json.loads(line.removeprefix(prefix))
            for line in (root / f"run-{i}.log").read_text().splitlines() if line.startswith(prefix)]
    assert len(rows) == 6
    assert [row["block"] for row in rows] == list(range(6))
    assert [row["idle"] for row in rows] == [False, True, False, True, True, False]
    assert all(row["wall_usec"] >= 1_800_000 and row["cpu_ticks"] > 0 and row["frames"] > 0 for row in rows)
    assert len({row["raw_view"] for row in rows}) == len({row["rgb_view"] for row in rows}) == 1
    assert rows[0]["raw_view"] != rows[0]["rgb_view"]
    for row in rows:
        row["cpu_core_percent"] = 100 * (row["cpu_ticks"] / hz) / (row["wall_usec"] / 1e6)
        row["response_ms"] = row["response_usec"] / 1000
    runs.append(rows)
summary = [
    {str(mode): {field: statistics.median(row[field] for row in rows[2:] if row["idle"] is mode)
                 for field in ["cpu_core_percent", "response_ms", "frames"]}
     for mode in [False, True]}
    for rows in runs
]
(root / "result.json").write_text(json.dumps(dict(clock_ticks_per_sec=hz, runs=runs, summary=summary), indent=2) + "\n")
print("GSA_PRIVATE_OFFICE_IDLE_NATIVE_MATCH 18")
print("GSA_PRIVATE_OFFICE_IDLE_ABBA", json.dumps(summary))

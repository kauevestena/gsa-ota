#!/usr/bin/env python3
"""Time diagnostic event delivery relative to launching the native engine.

The engine values are monotonic microseconds since engine start. Host
receipt timestamps are upper bounds because subprocess startup, buffering,
scheduling and pipe delivery may contribute. No hardware FPS inference.
"""
import json
import subprocess
import sys
import time

MARKER = "GSA_OTA_NATIVE_ACTION_EVENT "
EVENTS = (
    "title_draw", "street_request", "street_draw", "e_occupied",
    "e_occupied_draw", "f_accepted", "f_accepted_draw",
    "c_accepted", "c_accepted_draw",
)

def run(argv):
    start = time.monotonic_ns()
    with subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, bufsize=1) as process:
        assert process.stdout is not None
        rows = {}
        for line in process.stdout:
            arrival = (time.monotonic_ns() - start) // 1000
            print(line, end="", flush=True)
            if line.startswith(MARKER):
                event, engine = json.loads(line[len(MARKER):])
                if event not in EVENTS or event in rows or not isinstance(engine, int) or engine <= 0:
                    raise RuntimeError("Unexpected native action event: " + line)
                rows[event] = {"engine_elapsed_us": engine, "host_receipt_upper_bound_us": arrival}
        result = process.wait()
    if result:
        return result
    if set(rows) != set(EVENTS):
        raise RuntimeError("Missing action milestone")
    if any(rows[a]["engine_elapsed_us"] > rows[b]["engine_elapsed_us"] for a, b in zip(EVENTS, EVENTS[1:])):
        raise RuntimeError("Native milestone order changed")
    if any(row["host_receipt_upper_bound_us"] < row["engine_elapsed_us"] for row in rows.values()):
        raise RuntimeError("Event receipt preceded engine clock")
    print("GSA_OTA_NATIVE_ACTION_PROCESS_RECEIPTS " + json.dumps(rows), flush=True)
    return 0

if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit("Usage: observe_native_action_process.py COMMAND [ARGS...]")
    raise SystemExit(run(sys.argv[1:]))

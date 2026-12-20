extends SceneTree

const Park = preload("res://campaign/park_sprint.gd")
const PATH := "res://tests/fixtures/park_sprint/cases.json"


func _initialize() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary or data.get("suite") != "park-sprint-replay/0.1.0" 			or data.get("source_revision") != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		quit(1)
		return
	var trace: Dictionary = data.crossing_trace
	var run := Park.new()
	for i in trace.steps.size():
		var tick: Array = trace.steps[i]
		if not run.step(tick[0], tick[1], tick[2], trace.mode, 0, 0, false):
			quit(1)
			return
		if i == 0 and not _matches(run.summary(), trace.expected_after_first, "westbound ignored"):
			return
	if not _matches(run.summary(), trace.expected, "swept crossing"):
		return
	var detached := run.summary()
	detached.medal = "gold"
	run.step(10, [203, -1.4], [210, -1.4], "bicycle", 20, 0, false)
	if not _matches(run.summary(), trace.expected, "frozen result"):
		return
	for practice: Dictionary in data.uniform_runs:
		run = _start(data, practice.mode)
		if run == null:
			return
		var from: Array = data.gates[0]
		var count := 0
		for leg in data.gates.size() - 1:
			var start: Array = data.gates[leg]
			var end: Array = data.gates[leg + 1]
			for tick in range(1, int(practice.steps_per_leg) + 1):
				var u: float = float(tick) / practice.steps_per_leg
				var at: Array = end if tick == practice.steps_per_leg else [
					lerpf(start[0], end[0], u), lerpf(start[1], end[1], u)]
				count += 1
				if not run.step(practice.step_s, from, at, practice.mode,
						5.0001 if count <= practice.unstable_steps else 5.0, -5.0, false):
					quit(1)
					return
				from = at
		if not _matches(run.summary(), {"state": practice.state, "medal": practice.medal,
				"seconds": practice.seconds, "samples": count, "stable": practice.stable}, practice.id):
			return
	for practice: Dictionary in data.after_start:
		run = _start(data, "bicycle")
		if run == null:
			return
		if not run.step(0.1, data.gates[0], practice.to, practice.mode, 0, 0, practice.fled):
			quit(1)
			return
		if not _matches(run.summary(), {"state": practice.state, "gate": 1, "seconds": 0, "samples": 0,
				"stable": 0, "medal": "none"}, practice.id):
			return
	run = Park.new()
	if run.step(-1, [-1, 0], [1, 0], "bicycle", 0, 0, false) 			or not run.step(1, [-1, 0], [1, 0], "car", 0, 0, false) 			or run.summary().state != "ready" or Park.medal_limits("bicycle") != [20, 24] 			or Park.medal_limits("handcart") != [59, 70]:
		quit(1)
		return
	print("GSA_OTA_PARK_SPRINT_REPLAY_PASS %d" %
		(1 + data.uniform_runs.size() + data.after_start.size()))
	quit()


func _start(data: Dictionary, platform: String) -> RefCounted:
	var run := Park.new()
	run.step(2.0, [data.grid_east_m, 0], data.gates[0], platform, 0, 0, false)
	if not _matches(run.summary(), {"state": "riding", "gate": 1, "seconds": 0, "samples": 0}, "untimed approach"):
		return null
	return run


func _matches(actual: Dictionary, expected: Dictionary, label: String) -> bool:
	for key in expected:
		if actual.get(key) != expected[key]:
			push_error("%s: %s expected %s, got %s" % [label, key, expected[key], actual.get(key)])
			quit(1)
			return false
	return true

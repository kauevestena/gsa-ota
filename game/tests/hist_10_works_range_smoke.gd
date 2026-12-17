extends SceneTree
const Ranges = preload("res://science/port_works_ranges.gd")
const FIXTURES := "res://tests/fixtures/hist-10-works-range/"
# Byte-for-byte gsa-spec at 1c7573cab350d82a91e25497c2aaf70538a2f0d9.

func _initialize() -> void:
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + "inputs.json"))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + "expected.json"))
	if not inputs is Dictionary or not expected is Dictionary or inputs.suite != expected.suite or inputs.cases.size() != 6:
		_fail("Missing shared range fixture.")
		return
	var accepted := 0
	for row: Dictionary in inputs.cases:
		var witness: Dictionary = expected.cases[row.id]
		var raw: Dictionary = witness.observation
		var got := Ranges.observe(PackedFloat64Array(row.pose_enu_m), row.heading_rad, int(row.tick))
		if got.get("station") != int(raw.station) or got.get("corridor") != inputs.area_id:
			_fail("Incorrect worksite station or area: " + row.id)
			return
		for antenna in ["front", "rear"]:
			for field in Ranges.FIELDS:
				if absf(got[antenna][field] - raw[antenna][field]) > 1e-9:
					_fail("Measured range differs: %s %s %s" % [row.id, antenna, field])
					return
		var pose := Ranges.solve(raw, row.time_s)
		if witness.solve == null:
			if not pose.is_empty():
				_fail("Out-of-lane ranges accepted.")
				return
			continue
		if pose.is_empty() or absf(pose.heading_rad - witness.solve.heading_rad) > 1e-8 or pose.time_s != row.time_s:
			_fail("Incorrect bearing or time: " + row.id)
			return
		for k in 3:
			if absf(pose.position_enu_m[k] - witness.solve.position_enu_m[k]) > 1e-7:
				_fail("Position differs: " + row.id)
				return
		var with_truth := raw.duplicate(true)
		with_truth.pose_enu_m = [0.0, 1.0, 2.0]
		with_truth.heading_rad = 0.75
		if Ranges.solve(with_truth, row.time_s) != pose:
			_fail("Capture truth must not influence the estimate.")
			return
		accepted += 1
	var valid: Dictionary = expected.cases["south-eastbound"].observation
	for changes: Dictionary in [{"corridor": "port_tunnel"}, {"zupt_portal": 0}, {"station": 40},
			{"station": 0.125}, {"rear": valid.front}]:
		var bad := valid.duplicate(true)
		bad.merge(changes, true)
		if not Ranges.solve(bad, 0.0).is_empty():
			_fail("Invalid station, portal or baseline accepted.")
			return
	for limit in [0.0, 25.0, INF]:
		var bad := valid.duplicate(true)
		bad.rear.up = limit
		if not Ranges.solve(bad, 0.0).is_empty():
			_fail("Invalid range accepted.")
			return
	if accepted != 5:
		_fail("Expected five accepted range-only observations.")
		return
	print("GSA_OTA_HIST10_WORKS_RANGE_PASS 6")
	quit()

func _fail(detail: String) -> void:
	push_error(detail)
	quit(1)

extends SceneTree

const QC := preload("res://science/hist_11_pavement_qc.gd")
const TRUTH := [12.0, -0.02, 0.0, 1.2]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the pinned pavement review fixture directory.")
		return
	var source: Variant = _load(args[0], "inputs.json")
	var expected: Variant = _load(args[0], "expected.json")
	if not source is Dictionary or not expected is Dictionary \
			or source.suite != "hist-11-sector-pavement-qc/0.1.0" or source.suite != expected.suite \
			or source.section_count != 64 or source.cases.size() != 9 or expected.results.size() != 9:
		_fail("Missing shared pavement cases.")
		return
	var truth: Array = []
	var station_by_id := {}
	for i in int(source.section_count):
		var key := _id(i)
		truth.append({"section_id": key, "values": TRUTH})
		station_by_id[key] = i
	var unchanged := JSON.stringify(truth)
	for i in source.cases.size():
		var witness: Dictionary = source.cases[i]
		var goal: Dictionary = expected.results[i]
		var skip := {}
		var overrides := {}
		for omitted: Variant in witness.omit:
			skip[int(omitted)] = true
		for row: Dictionary in witness.overrides:
			overrides[int(row.section)] = row
		var observations := []
		for station in int(source.section_count):
			if not skip.has(station):
				var override: Dictionary = overrides.get(station, {})
				observations.append(_measurement(station, override.get("points", source.default_points),
					override.get("errors", witness.default_errors)))
		for row: Dictionary in witness.append:
			observations.append(_measurement(row.section, row.points, row.errors))
		var held := JSON.stringify(observations)
		var result := QC.review(truth, observations)
		if result.is_empty() or witness.id != goal.id or result.passes != goal.passes \
				or result.covered != goal.covered or absf(result.coverage - goal.coverage) > 1.0e-12 \
				or result.failure_keys != goal.failure_keys or JSON.stringify(observations) != held \
				or JSON.stringify(truth) != unchanged:
			_fail("Wrong pavement result: " + witness.id)
			return
		var gaps := []
		for id: String in result.recollect_sections:
			gaps.append(station_by_id.get(id, -1))
		var expected_gaps: Array[int] = []
		for index: Variant in goal.recollect_sections:
			expected_gaps.append(int(index))
		if gaps != expected_gaps:
			_fail("Wrong pavement recollection order: " + witness.id)
			return
		for field in TRUTH.size():
			var wanted: Variant = goal.rmse[field]
			var got: Variant = result.rmse[field]
			if (wanted == null and got != null) or \
					(wanted != null and (got == null or absf(got - wanted) > 5.0e-10)):
				_fail("Wrong covered-only pavement RMSE: " + witness.id)
				return
	if not QC.review([], []).is_empty() or not QC.review(truth, [
			{"section_id": "s000", "point_count": 15, "values": [INF, 0, 0, 0]}]).is_empty():
		_fail("Invalid pavement input must not pass.")
		return
	print("GSA_OTA_HIST11_PAVEMENT_QC_PASS 9 original-rule shared fixtures")
	quit()


func _id(station: Variant) -> String:
	return String(station) if station is String else "s%03d" % int(station)


func _measurement(station: Variant, points: int, error: Array) -> Dictionary:
	var values := PackedFloat64Array()
	for i in TRUTH.size():
		values.append(TRUTH[i] + error[i])
	return {"section_id": _id(station), "point_count": points, "values": values}


func _load(directory: String, filename: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(filename)))


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

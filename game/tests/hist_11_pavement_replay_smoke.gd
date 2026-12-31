extends SceneTree

const Prepared := preload("res://campaign/hist_11_pavement_practice_data.gd")
const Replay := preload("res://science/hist_11_pavement_replay.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the shared pavement replay fixture directory.")
		return
	var p := args[0]
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("inputs.json")))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("expected.json")))
	if not fixture is Dictionary or not expected is Dictionary \
			or fixture.suite != "hist-11-sector-pavement-replay/0.1.0" or expected.suite != fixture.suite \
			or fixture.cases.size() != 2 or expected.results.size() != 2:
		_fail("Missing shared pavement replay cases.")
		return
	for c in fixture.cases.size():
		var scenario: Dictionary = fixture.cases[c]
		var answer: Dictionary = expected.results[c]
		var source := Prepared.rows(fixture, scenario)
		var report := Replay.review(fixture.sector, source.lidar, source.cameras)
		if var_to_bytes(report) != var_to_bytes(Replay._review(fixture.sector, source.lidar, source.cameras, false)):
			_fail("Validated station bin changed the ordered replay.")
			return
		var qc: Dictionary = report.get("quality", {})
		if answer.id != scenario.id or qc.is_empty():
			_fail("Invalid replay: " + str(scenario.id))
			return
		for field: String in ["passes", "covered", "coverage", "failure_keys"]:
			if qc[field] != answer[field]:
				_fail("Wrong %s for %s: %s != %s" % [field, scenario.id, qc[field], answer[field]])
				return
		var gap_indices := {}
		var recollect := []
		for key: String in answer.gaps:
			gap_indices[int(key)] = answer.gaps[key]
			recollect.append("%s_strip_0_st_%03d" % [fixture.sector.id, int(key)])
		if report.support_gaps != gap_indices or qc.recollect_sections != recollect:
			_fail("Recollection gaps changed or were infilled.")
			return
		var n := sqrt(float(answer.covered))
		var want := [0.0, 0.0, 2.124 / n, 0.3 / n]
		for i in want.size():
			if absf(qc.rmse[i] - want[i]) > 5.0e-10:
				_fail("Wrong covered-only pavement RMSE.")
				return
		var noisy: Dictionary = report.observations[int(fixture.noisy_station.index)]
		if noisy.size() != expected.noisy_observation.size():
			_fail("Unexpected noisy observation fields.")
			return
		for key: String in expected.noisy_observation:
			var target: Variant = expected.noisy_observation[key]
			var matches: bool = noisy.has(key) and (absf(noisy[key] - target) <= 5.0e-10 \
				if target is float else noisy[key] == target)
			if not matches:
				_fail("Noisy observation changed: " + key)
				return
		if source.lidar.size() != 1024:
			_fail("Wide-only fixture removed returns instead of moving them.")
			return
	if Replay._round_rut(1.2345) != 1.234 or Replay._round_rut(1.2355) != 1.236:
		_fail("Original midpoint rounding must use ties to even.")
		return
	# Both validators see exact one-metre boundaries, dropped nonfinite/
	# outside records and malformed matching/nonmatching camera rows.
	var base := Prepared.rows(fixture, fixture.cases[0])
	for case in 6:
		var lidar: Array = base.lidar.duplicate(true)
		var cameras: Array = base.cameras.duplicate(true)
		match case:
			0:
				lidar.append_array([{"chainage_m": -0.000001}, {"chainage_m": INF}, {"chainage_m": 64.0}])
			1:
				for e: float in [0.0, 0.999999999, 1.0, 63.999999999]:
					lidar.append({"chainage_m": e, "offset_m": 0.08, "synthetic_rain": false, "up_m": 100.06})
			2:
				cameras.append({"chainage_m": 1.0, "strip_index": 0, "lens_obstruction": 0.2, "occluded": false, "rut_mm": 0.0})
			3:
				cameras.append({"chainage_m": 2.0, "strip_index": 0, "lens_obstruction": "bad", "occluded": false, "rut_mm": 0.0})
			4:
				cameras.append({"chainage_m": 2.0, "strip_index": 1, "lens_obstruction": "bad"})
			5:
				cameras.append({"chainage_m": 64.0, "strip_index": 0, "lens_obstruction": "bad"})
		var before := var_to_bytes([lidar, cameras])
		var trial := Replay.review(fixture.sector, lidar, cameras)
		var reference := Replay._review(fixture.sector, lidar, cameras, false)
		if var_to_bytes(trial) != var_to_bytes(reference) or var_to_bytes([lidar, cameras]) != before or (case == 3 and not trial.is_empty()):
			_fail("Validated one-metre bin boundary or rejection differs: " + str(case))
			return
	print("GSA_OTA_HIST11_VALIDATED_STATION_BIN_PASS 8")
	print("GSA_OTA_HIST11_PAVEMENT_REPLAY_PASS 61/64 and 60/64 original-rule stations")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

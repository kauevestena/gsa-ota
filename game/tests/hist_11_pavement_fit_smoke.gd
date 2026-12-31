extends SceneTree

const Fit := preload("res://science/hist_11_pavement_fit.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the shared pavement station fit fixture directory.")
		return
	var p := args[0]
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("inputs.json")))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("expected.json")))
	if not source is Dictionary or not expected is Dictionary \
			or source.suite != "hist-11-sector-pavement-fit/0.1.0" or expected.suite != source.suite \
			or source.cases.size() != 9 or expected.results.size() != 9:
		_fail("Missing original-rule pavement station fit cases.")
		return
	var before := JSON.stringify(source)
	var gaps := 0
	for i in source.cases.size():
		var case: Dictionary = source.cases[i]
		var answer: Dictionary = expected.results[i]
		var result := Fit.observe(case.station_center_en_m, case.extractor_explicit_gap,
			case.extracted_rut_depth_mm, case.section_points_enu_m)
		if answer.id != case.id:
			_fail("Fixture ordering diverged: " + str(case.id))
			return
		if answer.observation == null:
			if not result.is_empty():
				_fail("Invented an observation for " + str(case.id))
				return
			gaps += 1
			continue
		if result.size() != answer.observation.size():
			_fail("Missing result for " + str(case.id))
			return
		for field: String in answer.observation:
			var tolerance := 5.0e-7 if field == "simulated_iri_m_per_km" else 5.0e-10
			if not result.has(field) or absf(result[field] - answer.observation[field]) > tolerance:
				_fail("Wrong %s for %s: %s != %s" % [field, case.id, result.get(field), answer.observation[field]])
				return
	if gaps != 4 or JSON.stringify(source) != before:
		_fail("Fixture replay changed inputs or lost a gap.")
		return
	print("GSA_OTA_HIST11_PAVEMENT_FIT_PASS 9 original-rule shared stations")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

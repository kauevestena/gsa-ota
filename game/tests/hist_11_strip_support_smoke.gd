extends SceneTree

const Strip := preload("res://science/hist_11_strip_support.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the shared centre-strip support fixture directory.")
		return
	var p := args[0]
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("inputs.json")))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(p.path_join("expected.json")))
	if not source is Dictionary or not expected is Dictionary \
			or source.suite != "hist-11-sector-strip-support/0.1.0" or expected.suite != source.suite \
			or source.cases.size() != 9 or expected.results.size() != 9:
		_fail("Missing original-rule centre-strip cases.")
		return
	var station := int(source.station_index)
	var unchanged := JSON.stringify(source)
	var gaps := 0
	for i in source.cases.size():
		var case: Dictionary = source.cases[i]
		var answer: Dictionary = expected.results[i]
		var result := Strip.review(station, case.lidar, case.camera)
		if result.is_empty() or answer.id != case.id:
			_fail("Invalid fixture case: " + str(case.id))
			return
		for field: String in ["section_chainage_m", "lidar_count", "usable_camera_count",
				"support_count", "gap_reason", "rut_mm"]:
			if result[field] != answer[field]:
				_fail("Wrong %s for %s: %s != %s" % [field, case.id, result[field], answer[field]])
				return
		gaps += int(result.gap_reason != null)
	if gaps != 6 or JSON.stringify(source) != unchanged or not Strip.review(-1, [], []).is_empty():
		_fail("Centre-strip replay changed inputs or accepted an invalid station.")
		return
	print("GSA_OTA_HIST11_STRIP_SUPPORT_PASS 9 original-rule shared stations")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

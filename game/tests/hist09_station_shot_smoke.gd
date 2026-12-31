extends SceneTree

const Boundary = preload("res://science/hist09_boundary_pair.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		return _fail("Pass the shared station-shot fixture directory")
	var input: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	if not input is Dictionary or not expected is Dictionary 			or input.get("suite") != "hist-09-station-shot/0.1.0" or expected.get("suite") != input.suite 			or not input.get("cases") is Array or not expected.get("point_enu_m") is Dictionary:
		return _fail("Invalid shared station-shot fixture")
	var accepted := 0
	var rejected := 0
	var seen := {}
	for case: Dictionary in input.cases:
		if seen.has(case.id) or not expected.point_enu_m.has(case.id):
			return _fail("Missing or duplicated case: " + str(case.id))
		seen[case.id] = true
		var reading: Dictionary = input.defaults.duplicate()
		reading.merge(case.shot, true)
		var point: Variant = Boundary.reduce_shot(input.site_id, input.station_ground_enu_m, reading)
		var want: Variant = expected.point_enu_m[case.id]
		if want == null:
			if point != null:
				return _fail("Invalid reading produced a point: " + str(case.id))
			rejected += 1
		else:
			if not point is Array or point.size() != 3 or not want is Array or want.size() != 3:
				return _fail("Missing reduced ENU: " + str(case.id))
			for axis in 3:
				if absf(point[axis] - want[axis]) > 0.000001:
					return _fail("Wrong reduced coordinate: " + str(case.id))
			accepted += 1
	if accepted != 6 or rejected != 8 or seen.size() != expected.point_enu_m.size():
		return _fail("Shared station-shot cases incomplete")
	print("GSA_OTA_HIST09_STATION_SHOT_PASS 14")
	quit(0)

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

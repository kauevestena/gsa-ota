extends SceneTree
## Independent suite values come from the exact shared checkout, not from this evaluator.
const Boundary = preload("res://science/hist09_boundary_pair.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the shared HIST-09 fixture directory")
		return
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	if not (inputs is Dictionary and inputs.get("suite") == "hist-09-boundary-pair/0.1.0" \
			and inputs.get("cases") is Array and inputs.cases.size() == 6):
		_fail("Invalid shared HIST-09 inputs")
		return
	var actual := {}
	for item: Dictionary in inputs.cases:
		if actual.has(item.id):
			_fail("Duplicate shared Serra case: " + item.id)
			return
		var frozen := var_to_bytes(item)
		var result := Boundary.review(item.published_enu_m, item.occupations)
		var reversed: Array = item.occupations.duplicate(true)
		reversed.reverse()
		if result.is_empty() or result != Boundary.review(item.published_enu_m, reversed) \
				or frozen != var_to_bytes(item):
			_fail("Serra pair depends on upload order or edits its inputs: " + item.id)
			return
		actual[item.id] = result
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	if not (expected is Dictionary and expected.get("suite") == inputs.suite \
			and expected.get("results") is Dictionary and expected.results.size() == actual.size()):
		_fail("Invalid shared HIST-09 expectations")
		return
	for id: String in actual:
		var left: Dictionary = actual[id]
		var right: Dictionary = expected.results.get(id, {})
		if left.size() != right.size():
			_fail("Missing result fields: " + id)
			return
		for field: String in left:
			if not _matches(left[field], right.get(field)):
				_fail("Serra mismatch in %s / %s" % [id, field])
				return
	# ENU origin translation must not erase centimetres through Vector3 rounding.
	var translated := Boundary.review([501345.0, 7401655.0, 130.0], [
		{"station": "A", "tick": 1, "point_enu_m": [501346.2, 7401656.6, 130.05]},
		{"station": "B", "tick": 2, "point_enu_m": [501346.2, 7401656.6, 129.95]},
	])
	if translated.get("resolved") != false or not _matches(translated.get("repeat_3d_m"), 0.1) \
			or not _matches(translated.get("horizontal_offset_m"), 2.0):
		_fail("Large ENU offsets lost the original repeatability witness")
		return
	print("GSA_OTA_HIST09_BOUNDARY_PAIR_PASS 6")
	quit()


func _matches(actual: Variant, expected: Variant) -> bool:
	if actual is Array:
		if not (expected is Array and actual.size() == expected.size()):
			return false
		for i in actual.size():
			if not _matches(actual[i], expected[i]):
				return false
		return true
	if (actual is float or actual is int) and (expected is float or expected is int):
		return absf(float(expected) - float(actual)) <= 1e-9
	return actual == expected


func _fail(problem: String) -> void:
	push_error(problem)
	quit(1)

extends SceneTree
## Reference fixture copied from gsa-spec at 501ec0b77d10c31a184b8b5123e69fd29ccef047.
const Filter = preload("res://science/hist08_rain_filter.gd")
const Practice = preload("res://campaign/hist_08_filter_practice.gd")
const INPUTS = "res://tests/fixtures/hist08_rain_inputs.json"
const EXPECTED = "res://tests/fixtures/hist08_rain_expected.json"


func _initialize() -> void:
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INPUTS))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED))
	var low: Array = inputs.synthetic_clip.min_enu_m
	var high: Array = inputs.synthetic_clip.max_enu_m
	if low.size() != 3 or high.size() != 3 or Practice.RAW.size() != 7:
		push_error("The practice crop and seven fixture returns are required")
		quit(1)
		return
	for axis in 3:
		if float(Practice.LOW[axis]) != float(low[axis]) or float(Practice.HIGH[axis]) != float(high[axis]):
			push_error("The player exercise changed the protected corridor crop")
			quit(1)
			return
	for i in Practice.RAW.size():
		var original: Dictionary = inputs.protected_uploads.corridor[i]
		var shown: Dictionary = Practice.RAW[i]
		if shown.id != original.id or shown.intensity != original.intensity:
			push_error("A point ID or binary32 intensity changed in practice")
			quit(1)
			return
		for axis in 3:
			if float(shown.position_enu_m[axis]) != float(original.position_enu_m[axis]):
				push_error("A raw point position changed in practice")
				quit(1)
				return
	var checked := 0
	for case: Dictionary in inputs.cases:
		var raw: Array = inputs.protected_uploads[case.upload].duplicate(true)
		match case.variant:
			"reverse":
				raw.reverse()
			"invert-hidden-labels":
				for item: Dictionary in raw:
					item.hidden_rain = not item.hidden_rain
		var unchanged := var_to_bytes(raw)
		for index in case.recipes.size():
			var recipe: String = case.recipes[index]
			var actual := Filter.review(raw, low, high, recipe == "filtered")
			var wanted: Dictionary = expected[case.id][index]
			if actual.get("input_count") != int(wanted.input_count) \
					or actual.get("removed_by_recipe") != int(wanted.removed_by_recipe) \
					or Array(actual.get("retained_ids", [])) != wanted.retained_ids \
					or Array(actual.get("derived_ids", [])) != wanted.derived_ids \
					or var_to_bytes(raw) != unchanged:
				push_error("HIST-08 raw reprocessing mismatch: %s %s actual=%s" % [case.id, recipe, actual])
				quit(1)
				return
			checked += 1
	# Ordinary surveying ENU and a reference outside precise grid-index range.
	# Both must preserve the centimetre/sub-metre neighbor layout.
	for offset: float in [7401820.0, 1e12]:
		var shifted: Array = inputs.protected_uploads.corridor.duplicate(true)
		for item: Dictionary in shifted:
			item.position_enu_m[0] += offset
			item.position_enu_m[1] += offset
		var actual := Filter.review(shifted, [offset, offset-1.0, -1.0], [offset+3.0, offset+1.0, 1.0], true)
		if actual.get("derived_ids") != ["A", "D", "E", "F"] or actual.get("removed_by_recipe") != 4:
			push_error("HIST-08 translated ENU changed the analytic witness")
			quit(1)
			return
	var invalid: Array = inputs.protected_uploads.radius.duplicate(true)
	invalid[1].id = invalid[0].id
	if not Filter.review(invalid, low, high, true).is_empty() or not Filter.review([], high, low, false).is_empty():
		push_error("Invalid HIST-08 evidence must not produce a report")
		quit(1)
		return
	print("GSA_OTA_HIST08_RAIN_RECIPE_PASS %d" % checked)
	quit()

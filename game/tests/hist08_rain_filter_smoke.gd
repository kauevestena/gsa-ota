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
	if not _compare_neighbor_order([-7400836.0, 0.0, 7400836.0, 8.1e11]):
		push_error("Indexed rain review did not match brute-force exact ordered IDs")
		quit(1)
		return
	var compact_edge := sqrt(0.45 * 0.45 + 1e-12) * 1.001 * 2147483646.0
	if not _compare_neighbor_order([-compact_edge, compact_edge, -1.2e9, 1.2e9]):
		push_error("Signed and wide rain-grid keys disagreed at their seam")
		quit(1)
		return
	var mixed: Array = inputs.protected_uploads.corridor.duplicate(true)
	var baseline := Filter.review(mixed, low, high, true)
	for far: float in [1.2e9, 8.1e11]:
		mixed.append({"id": "outside", "position_enu_m": [far, 0.0, 0.0], "intensity": 0.8})
		var before := var_to_bytes(mixed)
		var witness := baseline.duplicate(true)
		witness.input_count += 1
		witness.removed_by_recipe += 1
		if Filter.review(mixed, low, high, true) != witness or var_to_bytes(mixed) != before:
			push_error("A late outlier changed the earlier ordinary grid results")
			quit(1)
			return
		mixed.pop_back()
	# One physical coordinate Array can be shared by several raw records.
	# A low-intensity row still provides support, and sharing the original
	# Array must not merge row identities or modify its values.
	for shift: float in [-7400836.0, 0.0, 1e12]:
		var shared := [shift + 0.125, 0.0, 0.0]
		var aliased: Array = [{"id": "bright-1", "intensity": 0.8, "position_enu_m": shared},
			{"id": "dim", "intensity": 0.1, "position_enu_m": shared},
			{"id": "bright-2", "intensity": 0.8, "position_enu_m": shared},
			{"id": "far", "intensity": 0.8, "position_enu_m": [shift + 3.0, 0.0, 0.0]}]
		for reverse: bool in [false, true]:
			if reverse:
				aliased.reverse()
			var before := var_to_bytes(aliased)
			var order := ["bright-2", "bright-1"] if reverse else ["bright-1", "bright-2"]
			var actual := Filter.review(aliased, [shift, -1.0, -1.0], [shift + 1.0, 1.0, 1.0], true)
			if actual.get("retained_ids") != order or actual.get("derived_ids") != order \
					or actual.get("removed_by_recipe") != 2 or var_to_bytes(aliased) != before:
				push_error("HIST-08 cached position identity, support, or raw bytes changed")
				quit(1)
				return
	# Packed doubles must retain exactly the same support/ordering at
	# ordinary ENU positions and both grid-index fallback magnitudes.
	for origin: float in [0.0, -7400836.0, 1e12]:
		var packed_witness: Array = []
		var expected_bright: Array[String] = []
		for cluster in 100:
			var x := origin + 4.0 * cluster
			var id := "bright-%d" % cluster
			expected_bright.append(id)
			packed_witness.append({"id": id, "position_enu_m": [x, 2.0, 3.0], "intensity": 0.8})
			packed_witness.append({"id": "dim-a-%d" % cluster, "position_enu_m": [x + 0.15, 2.0, 3.0], "intensity": 0.1})
			packed_witness.append({"id": "dim-b-%d" % cluster, "position_enu_m": [x + 0.30, 2.0, 3.0], "intensity": 0.1})
			packed_witness.append({"id": "isolated-%d" % cluster, "position_enu_m": [x + 1.5, 2.0, 3.0], "intensity": 0.8})
		for reversed: bool in [false, true]:
			if reversed:
				packed_witness.reverse()
				expected_bright.reverse()
			var exact_raw := var_to_bytes(packed_witness)
			var packed_result := Filter.review(packed_witness, [origin, 1.0, 2.0], [origin + 400, 3.0, 4.0], true)
			if packed_result.get("retained_ids") != expected_bright or packed_result.get("derived_ids") != expected_bright \
					or packed_result.get("removed_by_recipe") != 300 or var_to_bytes(packed_witness) != exact_raw:
				push_error("Packed coordinate support or row ordering changed")
				quit(1)
				return
	# Every signed neighboring cell, including diagonal corners, must
	# supply both raw dim returns even when the compact cell is far from zero.
	var adjacent_width := sqrt(0.45 * 0.45 + 1e-12) * 1.001
	var adjacent_cases := 0
	for base_cell: int in [-16000000, 13, 16000000, 2700000000]:
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					if x == 0 and y == 0 and z == 0:
						continue
					var p: Array = []
					var q: Array = []
					for offset: int in [x, y, z]:
						var center := (base_cell + 0.5) * adjacent_width
						var edge := center + offset * 0.499 * adjacent_width
						p.append(edge)
						q.append(edge + offset * 0.002 * adjacent_width)
						if floori(q[-1] / adjacent_width) - floori(p[-1] / adjacent_width) != offset:
							push_error("Neighbor fixture must cross the specified cell boundary")
							quit(1)
							return
					var rows: Array = [{"id": "bright", "position_enu_m": p, "intensity": 0.8},
						{"id": "dim-a", "position_enu_m": q, "intensity": 0.1},
						{"id": "dim-b", "position_enu_m": q.duplicate(), "intensity": 0.1}]
					var unchanged_rows := var_to_bytes(rows)
					var bound := base_cell * adjacent_width
					var result := Filter.review(rows, [bound - 1, bound - 1, bound - 1],
						[bound + 1, bound + 1, bound + 1], true)
					if result.get("retained_ids") != ["bright"] or result.get("derived_ids") != ["bright"] \
							or result.get("removed_by_recipe") != 2 or var_to_bytes(rows) != unchanged_rows:
						push_error("A signed adjacent cell no longer supplies its exact raw supports")
						quit(1)
						return
					adjacent_cases += 1
	print("GSA_OTA_HIST08_COMPACT_NEIGHBOR_OFFSETS_PASS %d" % adjacent_cases)
	print("GSA_OTA_HIST08_PACKED_NEIGHBOR_SUPPORT_PASS 6")
	print("GSA_OTA_HIST08_POSITION_HANDOFF_PASS 6")
	print("GSA_OTA_HIST08_RAIN_INTEGER_GRID_PASS 130")
	print("GSA_OTA_HIST08_RAIN_NEIGHBOR_ORDER_PASS 128")
	print("GSA_OTA_HIST08_RAIN_RECIPE_PASS %d" % checked)
	quit()

# Independent direct-neighbor oracle. Generate in cell units so same-cell
# corners, adjacent cells, and the large-index fallback all get exercised.
func _compare_neighbor_order(transfers: Array) -> bool:
	var random := RandomNumberGenerator.new()
	random.seed = 117305
	for transfer: float in transfers:
		for case in 32:
			var raw: Array = []
			var root := transfer + (case % 4) * 0.45
			for j in 28:
				var p := [root + random.randi_range(-3,3) * 0.225 + random.randf_range(-0.01,0.01),
					-root + random.randi_range(-3,3) * 0.225 + random.randf_range(-0.01,0.01),
					99.65 + random.randi_range(-2,2) * 0.225]
				raw.append({"id": "row-%d" % j, "position_enu_m": p,
					"intensity": [0.17, 0.23999997973442078, 0.23999999463558197, 0.8][j % 4],
					"hidden_rain": j % 5 == 0})
			if case % 2 == 1:
				raw.reverse()
			var low := [root - 0.40, -root - 0.40, 99.25]
			var high := [root + 0.40, -root + 0.40, 100.05]
			var retained: Array[String] = []
			var derived: Array[String] = []
			for j in raw.size():
				if PackedFloat32Array([raw[j].intensity])[0] < 0.23999999463558197:
					continue
				var n := 0
				var p: Array = raw[j].position_enu_m
				for k in raw.size():
					if j == k:
						continue
					var q: Array = raw[k].position_enu_m
					var e: float = p[0] - q[0]
					var north: float = p[1] - q[1]
					var u: float = p[2] - q[2]
					if e * e + north * north + u * u <= 0.45 * 0.45 + 1e-12:
						n += 1
				if n >= 2:
					retained.append(raw[j].id)
					if p[0] >= low[0] and p[0] <= high[0] and p[1] >= low[1] and p[1] <= high[1] \
							and p[2] >= low[2] and p[2] <= high[2]:
						derived.append(raw[j].id)
			var untouched := var_to_bytes(raw)
			var actual := Filter.review(raw, low, high, true)
			if actual.get("retained_ids") != retained or actual.get("derived_ids") != derived \
					or actual.get("removed_by_recipe") != raw.size() - retained.size() or var_to_bytes(raw) != untouched:
				return false
	return true

extends SceneTree
const Density := preload("res://science/hist08_rain_office_density.gd")
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const DIR := "res://tests/fixtures/hist08_office_density/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "expected.json"))
	if spec.suite != "hist-08-original-office-density/0.1.0" or expected.suite != spec.suite:
		return _fail("Wrong shared prepared original Office cloud")
	for case: Dictionary in spec.cases:
		var points := Density.prepared_example(int(case.fill_first_cells), int(case.points_per_cell))
		if case.get("omit_last_sample",false):
			points.pop_back()
		if case.get("append_last_identity_and_spatial_duplicates",false):
			var last := points.back() as Dictionary
			points.append(last)
			var copy := last.duplicate()
			copy.id = 10001
			points.append(copy)
		for p: Array in case.get("explicit_enu_m",[]):
			var id := points.size() + 1
			points.append({"id": id, "time_s": 1.0 + id/60.0, "number": 1, "position_enu_m": p})
		var original := var_to_bytes(points)
		var actual := Density.review(points)
		if actual.is_empty() or actual.useful_cells != expected.useful_cells \
				or actual.useful_area_m2 != expected.useful_area_m2 or var_to_bytes(points) != original:
			return _fail("Original support or prepared points changed")
		for key: String in expected.cases[case.id]:
			var want: Variant = expected.cases[case.id][key]
			if Density._finite_number(want):
				if absf(actual[key] - want) > 1e-12:
					return _fail("Incorrect %s for %s" % [key,case.id])
			elif not _same(actual[key], want):
				return _fail("Incorrect %s for %s" % [key,case.id])
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_DENSITY_PASS ", spec.cases.size())
	if not _exact_key_partition():
		return _fail("Compact sample identity changed a quantized position, time or return")
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_KEY_PASS")
	var polar := "res://campaign/hist_08_original_polar_practice.tscn"
	change_scene_to_file(polar)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	_press(KEY_TAB)
	await process_frame
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "RainDensity":
		return _fail("Keyboard cannot reach the original Office quality example")
	_press(KEY_ENTER)
	await scene_changed
	var options: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != options or not result.text.contains("90.00%) · PASS") 			or not result.text.contains("4.500 pts/m² · FAIL"):
		return _fail("Missing first half of the coverage/density reversal")
	_press(KEY_ENTER)
	await process_frame
	_press(KEY_DOWN)
	await process_frame
	_press(KEY_ENTER)
	await process_frame
	if options.selected != 1 or not result.text.contains("89.67%) · FAIL") 			or not result.text.contains("5.156 pts/m² · PASS"):
		return _fail("Keyboard selection did not show the complementary result")
	var image := OS.get_environment("GSA_RAIN_DENSITY_SCREENSHOT")
	if not image.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(image) != OK:
			return _fail("Could not record the quality comparison view")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != polar:
		return _fail("Office quality example cannot return to recorded returns")
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_DENSITY_PRACTICE_PASS")
	quit(0)


func _exact_key_partition() -> bool:
	var points := Density.prepared_example(300, 24)
	var ids := {}
	var words := {}
	var next_id := points.size() + 1
	for time: float in [-9007000.0, -4.294967296, -0.0000000005, 0.0,
			4.294967296, 9007000.0]:
		for east: float in [Avenue.WEST, Avenue.WEST + 0.00001, Avenue.EAST]:
			for north: float in [Avenue.NORTH - Avenue.HALF_WIDTH, Avenue.NORTH + Avenue.HALF_WIDTH]:
				for up: float in [Avenue.ROAD_UP - 0.39999, Avenue.ROAD_UP + 0.39999]:
					for number in [1, 2, 3]:
						var row := {"id": next_id, "time_s": time, "number": number,
							"position_enu_m": [east, north, up]}
						points.append(row)
						var copy := row.duplicate()
						copy.id = next_id + 1
						points.append(copy)
						next_id += 2
	for row in points:
		var p: Array = row.position_enu_m
		var old := "%d:%d:%d:%d:%d" % [Density._round_even(row.time_s * 1e9),
			Density._round_even(p[0] * 1e5), Density._round_even(p[1] * 1e5),
			Density._round_even(p[2] * 1e5), row.number]
		var packed: Variant = Density._measured_key(row.time_s, p, row.number)
		if packed != _old_measured_words(row.time_s, p, row.number):
			return false
		if not packed is Vector4i or (ids.has(old) and ids[old] != packed) \
				or (words.has(packed) and words[packed] != old):
			return false
		ids[old] = packed
		words[packed] = old
	# Compare exact encoded words against the independent scalar helper,
	# not just whether two partitions happen to have the same size.
	var rng := RandomNumberGenerator.new()
	rng.seed = 80513
	for i in 4096:
		var time := (rng.randi_range(-9007000, 9007000) + (0.5 if i % 2 == 0 else -0.5)) / 1e9
		var p := [(Density.EAST_KEY_ORIGIN + 2 + rng.randi_range(0, 29999996) + 0.5) / 1e5,
			(Density.NORTH_KEY_ORIGIN + 2 + rng.randi_range(0, 399990) - 0.5) / 1e5,
			(Density.UP_KEY_ORIGIN + 2 + rng.randi_range(0, 79990) + 0.5) / 1e5]
		var number := 1 + i % 3
		if i % 4 == 0:
			time = time + 9006999.0
		elif i % 4 == 1:
			time = time - 9006999.0
		if Density._measured_key(time, p, number) != _old_measured_words(time, p, number):
			return false
	return Density.review(points).unique == words.size()


func _old_measured_words(time: float, p: Array, number: int) -> Vector4i:
	var t := Density._round_even(time * 1e9)
	var x := Density._round_even(p[0] * 1e5)
	var y := Density._round_even(p[1] * 1e5)
	var z := Density._round_even(p[2] * 1e5)
	var spatial := (((x - Density.EAST_KEY_ORIGIN) << 19) | (y - Density.NORTH_KEY_ORIGIN)) << 19
	spatial |= ((z - Density.UP_KEY_ORIGIN) << 2) | number
	return Vector4i(t & 0xffffffff, t >> 32, spatial & 0xffffffff, spatial >> 32)


func _same(actual: Variant, expected: Variant) -> bool:
	if actual is Array and expected is Array:
		if actual.size() != expected.size():
			return false
		for i in actual.size():
			if not _same(actual[i], expected[i]):
				return false
		return true
	if Density._finite_number(actual) and Density._finite_number(expected):
		return absf(actual - expected) <= 1e-12
	return actual == expected


func _press(key: Key) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

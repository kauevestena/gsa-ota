extends SceneTree
const Polar := preload("res://science/hist08_rain_polar_replay.gd")
const DIR := "res://tests/fixtures/hist08_polar_office/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var demo := "res://campaign/hist_08_original_polar_demo.json"
	if FileAccess.get_file_as_bytes(demo) != FileAccess.get_file_as_bytes(DIR + "inputs.json"):
		return _fail("Lesson data is not the same recorded slice as the source fixture")
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "expected.json"))
	if inputs.suite != "hist-08-original-polar-office/0.1.0" or expected.suite != inputs.suite:
		return _fail("Wrong prepared original range packet")
	var raw: Dictionary = inputs.slice
	if raw.has("pose") or raw.has("position_enu_m"):
		return _fail("A replay packet must not include capture truth")
	var unchanged := var_to_bytes(raw)
	for filtered: bool in [false,true]:
		var replay := Polar.replay(raw,filtered)
		if replay.is_empty() or replay.samples.size() != 7 or replay.report.is_empty():
			return _fail("Seven fixed polar returns must reach the teaching review")
		var wanted: Dictionary = expected.review.filtered if filtered else expected.review.unfiltered
		var derived: Array[String] = []
		for id: String in replay.report.derived_ids:
			derived.append(expected.georeferenced[int(id)-17*1024].label)
		if derived != wanted.office_labels or replay.report.removed_by_recipe != int(wanted.recipe_removed):
			return _fail("Original membership changed after recipe and crop")
		for i in replay.samples.size():
			var actual: Dictionary = replay.samples[i]
			var ref: Dictionary = expected.georeferenced[i]
			if actual.id != int(ref.id) or actual.number != int(ref.number) or actual.rain != ref.rain \
					or absf(actual.intensity-ref.intensity) > 1e-15 or actual.time_s != 17/60.0:
				return _fail("Original recorded return metadata changed")
			for axis in 3:
				if absf(actual.position_enu_m[axis]-ref.position_enu_m[axis]) > 1e-7:
					return _fail("Polar projection changed a reconstructed coordinate")
		var flipped := raw.duplicate(true)
		for r: Dictionary in flipped.returns:
			r.rain = not r.rain
		var flipped_result := Polar.replay(flipped,filtered)
		if flipped_result.get("report") != replay.report or var_to_bytes(raw) != unchanged:
			return _fail("Hidden rain truth or the protected packet influenced review")
	var bad := raw.duplicate(true)
	bad.mount.time_offset_s = 0.1
	if not Polar.replay(bad,true).is_empty():
		return _fail("An incompatible mount cannot produce a reviewed cloud")
	bad = raw.duplicate(true)
	bad.rain_ranges.zupt_portal = 0
	if not Polar.replay(bad,true).is_empty():
		return _fail("Tunnel-tagged observations cannot enter a Waterfront replay")
	print("GSA_OTA_HIST08_ORIGINAL_POLAR_OFFICE_PASS 7")
	var ranges := "res://campaign/hist_08_range_practice.tscn"
	change_scene_to_file(ranges)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "RainPolar":
		return _fail("The range lesson does not lead to the recorded Office comparison")
	_press(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != "res://campaign/hist_08_original_polar_practice.tscn":
		return _fail("Recorded Office practice did not open")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if not result.text.contains("A, D, E, F, G") or not result.text.contains("0 removed"):
		return _fail("The initial review must use the original crop with the recipe off")
	_press(KEY_TAB)
	await process_frame
	focus = root.gui_get_focus_owner()
	if focus == null or focus.name != "On":
		return _fail("Recipe comparison is not keyboard-accessible")
	_press(KEY_ENTER)
	await process_frame
	if not result.text.contains("A, D, E, F") or result.text.contains(", G") or not result.text.contains("3 removed"):
		return _fail("Filtered readout does not show the original Office result")
	var image := OS.get_environment("GSA_RAIN_POLAR_SCREENSHOT")
	if not image.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(image) != OK:
			return _fail("Could not preserve the recorded Office practice view")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != ranges:
		return _fail("The recorded Office comparison must return to the range lesson")
	print("GSA_OTA_HIST08_ORIGINAL_POLAR_PRACTICE_PASS")
	quit(0)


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

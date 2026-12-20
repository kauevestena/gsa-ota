extends SceneTree
const Panels := preload("res://science/hist08_rain_office_panels.gd")
const Avenue := preload("res://campaign/hist_08_reference_map.gd")
const DIR := "res://tests/fixtures/hist08_office_panels/"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "expected.json"))
	if spec.suite != "hist-08-original-office-panels/0.1.0" or expected.suite != spec.suite 			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" 			or not _same(spec.reference_enu_m, Avenue.CHECKS):
		return _fail("Wrong original check-panel reference.")
	for case: Dictionary in spec.cases:
		var rows := Panels.prepared_example(case.residuals_by_panel_m, case.get("additional_enu_m", []))
		var before := var_to_bytes(rows)
		var report := Panels.review(rows)
		if report.is_empty() or var_to_bytes(rows) != before:
			return _fail("Panel review could not read the prepared evidence without editing it.")
		for key in expected.cases[case.id]:
			if not report.has(key) or not _same(report[key], expected.cases[case.id][key]):
				return _fail("Panel check %s differs on %s." % [key, case.id])
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PASS ", spec.cases.size())
	var density := "res://campaign/hist_08_original_density_practice.tscn"
	change_scene_to_file(density)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	var link := root.gui_get_focus_owner()
	if link == null or link.name != "RainPanels":
		return _fail("Keyboard cannot reach check-panel practice from coverage and density.")
	_press(KEY_ENTER)
	await scene_changed
	var choices: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != choices or not result.text.contains("0.25 m · FAIL") \
			or not result.text.contains("0.00 m · PASS"):
		return _fail("The common-bias comparison is missing.")
	for case in [1, 2]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		var expected_text := "0.14 m · FAIL" if case == 1 else "Insufficient data"
		if choices.selected != case or not result.text.contains(expected_text) or not result.text.contains("· PASS"):
			return _fail("Unexpected keyboard comparison for choice %d." % case)
	var screenshot := OS.get_environment("GSA_RAIN_PANELS_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(screenshot) != OK:
			return _fail("Could not record the practice result.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != density:
		return _fail("Check-panel practice did not return to density.")
	print("GSA_OTA_HIST08_ORIGINAL_OFFICE_PANELS_PRACTICE_PASS")
	quit(0)


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _same(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return absf(a - b) <= 1e-9
	return a == b


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

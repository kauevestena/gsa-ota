extends "res://tests/hist08_original_office_panels_smoke.gd"
const Comparison := preload("res://science/hist08_cumulative_office.gd")
const ROOT := "res://tests/fixtures/hist08_cumulative_office/"
const PANEL_SCENE := "res://campaign/hist_08_original_panels_practice.tscn"
const EXERCISE := "res://campaign/hist_08_cumulative_practice.tscn"


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "inputs.json"))
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "expected.json"))
	if spec.suite != "hist-08-original-cumulative-office/0.1.0" or reference.suite != spec.suite \
			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or spec.cases.size() != 5:
		return _fail("Wrong cumulative Office fixture.")
	var evidence := {}
	for name: String in spec.cases:
		var case: Dictionary = spec.cases[name]
		var rows := Comparison.prepared(case.protected)
		var before := var_to_bytes(rows)
		var actual := Comparison.review(rows, case.protected.size(), case.filter)
		if actual.is_empty() or not _same(actual.witness, reference.reports[name]) or var_to_bytes(rows) != before:
			return _fail("Original cumulative report differs in %s: %s." % [name, actual.get("witness")])
		evidence[name] = actual
	var off: Dictionary = evidence.full_filter_off
	var on: Dictionary = evidence.full_same_batches_filter_on
	if evidence.west_offloaded != evidence.middle_still_pending or off.derived_ids != on.derived_ids \
			or off.retained_ids[3005] != 3006 or on.retained_ids[3005] != 3007:
		return _fail("Pending data changed the report, or recipe renumbered evidence.")
	print("GSA_OTA_HIST08_CUMULATIVE_OFFICE_PASS 5")
	change_scene_to_file(PANEL_SCENE)
	await scene_changed
	_press(KEY_TAB)
	await process_frame
	var link := root.gui_get_focus_owner()
	if link == null or link.name != "RainCumulative":
		return _fail("Cumulative comparison is not keyboard-reachable from the panel checks.")
	_press(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != EXERCISE:
		return _fail("The panel exercise did not open the cumulative comparison.")
	var choices: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != choices or result.text != "No protected evidence. No Office report.":
		return _fail("The opening pending view is missing.")
	var partial := ""
	for case in [1, 2, 3, 4]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		if choices.selected != case:
			return _fail("The keyboard did not select the expected comparison.")
		match case:
			1:
				partial = result.text
				if not partial.contains("150 / 300"):
					return _fail("The west upload did not cover half the pavement.")
			2:
				if result.text != partial:
					return _fail("Pending middle evidence appeared in the Office.")
			3:
				if not result.text.contains("Geometry: PASS") or not result.text.contains("NOT ELIGIBLE"):
					return _fail("Unfiltered quality incorrectly bypassed the recipe.")
			4:
				if not result.text.contains("Recipe removed: 1") or not result.text.contains("Report: ELIGIBLE"):
					return _fail("The filtered report's removal or eligibility is missing.")
	var shot := OS.get_environment("GSA_CUMULATIVE_OFFICE_SCREENSHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(shot) != OK:
			return _fail("Could not save the cumulative Office screen.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != PANEL_SCENE:
		return _fail("The cumulative comparison did not return to the panel checks.")
	print("GSA_OTA_HIST08_CUMULATIVE_OFFICE_PRACTICE_PASS")
	quit(0)

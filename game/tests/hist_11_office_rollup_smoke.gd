extends "res://tests/hist08_original_office_panels_smoke.gd"
const Rollup := preload("res://science/hist_11_office_rollup.gd")
const Screen := preload("res://campaign/hist_11_rollup_practice.gd")


func _run() -> void:
	var inputs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Screen.INPUTS))
	var wanted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist11_rollup/expected.json"))
	if inputs.layout != Rollup.SECTORS or wanted.metric_rows.size() != 6:
		return _fail("Wrong Office roll-up witness.")
	var in_bytes := var_to_bytes(inputs)
	var got := Rollup.summarize(inputs.prepared_reports, inputs.upload_metric_failure, inputs.format_metric_failure)
	if not _same(got, wanted) or var_to_bytes(inputs) != in_bytes:
		return _fail("The roll-up must match the original scientific rows, reason order and all areas.")
	var reversed: Array = inputs.prepared_reports.duplicate()
	reversed.reverse()
	if not _same(Rollup.summarize(reversed, inputs.upload_metric_failure, inputs.format_metric_failure), wanted):
		return _fail("Arrival order changed manifest-order ties.")
	var altered: Array = inputs.prepared_reports.duplicate(true)
	altered[0].cloud[0][2] = 0.01
	if not _same(Rollup.summarize(altered, inputs.upload_metric_failure, inputs.format_metric_failure), wanted):
		return _fail("A lower passed value overrode a failed metric.")
	altered[3].areas.append(altered[0].areas[0])
	wanted.areas.append(altered[0].areas[0])
	wanted.reasons.append("cq.failure.format_valid")
	if not _same(Rollup.summarize(altered, inputs.upload_metric_failure, "cq.failure.format_valid"), wanted):
		return _fail("A duplicate area was lost or administrative reasons reordered.")
	if not Rollup.summarize([{}, {}], null, null).is_empty():
		return _fail("An invalid prepared report was accepted.")
	print("GSA_OTA_HIST11_OFFICE_ROLLUP_PASS 6")
	change_scene_to_file(Screen.OFFICE)
	await scene_changed
	for i in 9:
		_press(KEY_TAB)
		await process_frame
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "RollupPractice":
		return _fail("The limiting Office result is not on the keyboard route.")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not Rect2(Vector2.ZERO, root.size).grow(-12).encloses(focus.get_global_rect()):
			return _fail("The limiting Office result button is clipped.")
	_press(KEY_ENTER)
	await scene_changed
	var card := current_scene.get_node("Center/Content")
	var lines: String = card.get_node("Rows").text
	for expected in ["87%   ·   Serra (failed)", "21 returns/m²   ·   Old Center (passed)",
			"0.071 m   ·   Waterfront (failed)", "95%   ·   Waterfront (passed)",
			"0.48%   ·   Port (passed)", "—   ·   Waterfront (insufficient data)"]:
		if not lines.contains(expected):
			return _fail("Missing prepared result: " + expected)
	if root.gui_get_focus_owner() != card.get_node("Back"):
		return _fail("The result page does not focus Back.")
	var path := OS.get_environment("GSA_OFFICE_ROLLUP_SCREENSHOT")
	if not path.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		for node: Control in card.get_children():
			if not Rect2(Vector2.ZERO, root.size).grow(-12).encloses(node.get_global_rect()):
				return _fail("The result page is clipped.")
		if root.get_texture().get_image().save_png(path) != OK:
			return _fail("Could not save the result witness.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != Screen.OFFICE or root.gui_get_focus_owner().name != "Back":
		return _fail("The limiting results did not restore Office focus.")
	print("GSA_OTA_HIST11_OFFICE_ROLLUP_PRACTICE_PASS")
	quit(0)

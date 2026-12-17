extends SceneTree

const PANELS := "res://campaign/hist_07_viaduct_panel_lesson.tscn"
const LESSON := "res://campaign/hist_07_viaduct_grid_lesson.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(PANELS)
	await scene_changed
	current_scene.get_node("Center/Content/Grid").pressed.emit()
	await scene_changed
	if current_scene.scene_file_path != LESSON:
		_fail("underside panels did not open coverage")
		return
	var content := current_scene.get_node("Center/Content")
	var exact: Button = content.get_node("Examples/Exact")
	if not exact.has_focus():
		_fail("coverage examples are not focused for keyboard input")
		return
	var samples := [["Exact", "90/100", "(pass)", "5.0000", "(pass)", "2000 total", []],
		["Sparse", "89/100", "(fail)", "5.0000", "(pass)", "2000 total", [Vector2i(80, 100)]],
		["WestGap", "89/100", "(fail)", "5.0000", "(pass)", "2000 total", [Vector2i(0, 20)]],
		["LowMean", "90/100", "(pass)", "4.9975", "(fail)", "1999 total", [Vector2i(80, 100)]]]
	for sample: Array in samples:
		content.get_node("Examples/" + sample[0]).pressed.emit()
		var coverage: String = content.get_node("Coverage").text
		var density: String = content.get_node("Density").text
		var strip = content.get_node("Grid/CoverageStrip")
		if sample[1] not in coverage or not coverage.ends_with(sample[2]) or \
				sample[3] not in density or sample[4] not in density or sample[5] not in density or \
				strip.counts.size() != 100 or strip.counts[6 if sample[0] == "WestGap" else 0] <= 20 or \
				strip.sections != sample[6]:
			_fail("wrong coverage/density result for " + sample[0])
			return
		var result: String = content.get_node("Result").text
		if sample[6].is_empty() != ("Recollect" not in result):
			_fail("recollection shown on wrong grid result")
			return
		for span: Vector2i in sample[6]:
			if ("%d–%d m from the west edge" % [span.x, span.y]) not in result:
				_fail("wrong west-relative recollection text")
				return
	content.get_node("Examples/Sparse").pressed.emit()
	var screenshot := OS.get_environment("GSA_OTA_GRID_LESSON_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(screenshot) != OK:
			_fail("could not record coverage lesson")
			return
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	Input.flush_buffered_events()
	await scene_changed
	if current_scene.scene_file_path != PANELS:
		_fail("Escape did not return to the underside panels")
		return
	print("GSA_OTA_VIADUCT_GRID_LESSON_PASS 4 comparisons, no delivery")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

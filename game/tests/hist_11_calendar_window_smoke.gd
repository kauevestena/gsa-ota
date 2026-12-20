extends "res://tests/hist08_original_office_panels_smoke.gd"
const Calendar := preload("res://campaign/hist_11_calendar_practice.gd")
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
const PRACTICE := "res://campaign/hist_11_calendar_practice.tscn"
const FIXTURE := "res://tests/fixtures/hist11_calendar/"


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE + "inputs.json"))
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE + "expected.json"))
	if spec.suite != "hist-11-calendar-window/0.1.0" or expected.suite != spec.suite or spec.cases.size() != 8 			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4":
		return _fail("Incorrect Great Survey calendar witness.")
	for witness: Dictionary in spec.cases:
		var report := Calendar.calendar_window(witness.accepted_s, witness.office_s)
		var answer: Dictionary = expected.cases[witness.id]
		if report.get("window") != answer.window or 				not _same(report.get("late_coords_fraction"), answer.late_coords_fraction):
			return _fail("Wrong calendar-window result for " + witness.id)
	if not Calendar.calendar_window(-1.0, 2.0).is_empty() or not Calendar.calendar_window(1.0, INF).is_empty():
		return _fail("Invalid calendar input produced a verdict.")
	print("GSA_OTA_HIST11_CALENDAR_WINDOW_PASS 8")
	change_scene_to_file(OFFICE)
	await scene_changed
	for i in 8:
		_press(KEY_TAB)
		await process_frame
	var focus := root.gui_get_focus_owner()
	if focus == null or focus.name != "DeadlinePractice":
		return _fail("Keyboard cannot reach the deadline exercise from Office.")
	_press(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != PRACTICE:
		return _fail("Unexpected deadline exercise target.")
	var options: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != options or not result.text.contains("on time"):
		return _fail("The deadline exercise did not open on the recommended time.")
	for outcome in ["2.5% late reduction", "30.0% late reduction", "expired"]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		if not result.text.contains(outcome):
			return _fail("Wrong keyboard outcome in the deadline exercise: " + result.text)
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != OFFICE:
		return _fail("Deadline practice did not return to the Office.")
	print("GSA_OTA_HIST11_CALENDAR_PRACTICE_PASS")
	quit(0)

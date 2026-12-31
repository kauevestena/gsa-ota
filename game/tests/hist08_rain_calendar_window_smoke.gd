extends "res://tests/hist08_original_office_panels_smoke.gd"
const Calendar := preload("res://campaign/hist_08_calendar_practice.gd")
const BRIEFING := "res://campaign/hist_08_reference_briefing.tscn"
const PRACTICE := "res://campaign/hist_08_calendar_practice.tscn"
const CASES := "res://tests/fixtures/hist08_calendar/cases.json"


func _run() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CASES))
	if spec.suite != "hist-08-calendar-window/0.1.0" or spec.cases.size() != 5 			or spec.source_revision != "bb4b6fc15fde66c893e6b1059a47b3425388e0f4" or Calendar.ACCEPTED != spec.accepted_s:
		return _fail("Wrong Night of Rain calendar witness.")
	for i in spec.cases.size():
		var test: Dictionary = spec.cases[i]
		if Calendar.OFFICE_TIMES[i] != test.office_s:
			return _fail("Prepared Office attempt differs from " + test.id)
		var report := Calendar.calendar_window(spec.accepted_s, test.office_s)
		if report.get("window") != test.window or report.get("elapsed_s") != test.elapsed_s 				or not _same(report.get("late_coords_fraction"), test.late_coords_fraction):
			return _fail("Wrong overnight calendar result for " + test.id)
	if not Calendar.calendar_window(Calendar.ACCEPTED, 0.0).is_empty() 			or not Calendar.calendar_window(Calendar.ACCEPTED, INF).is_empty():
		return _fail("Invalid or reset calendar produced a verdict.")
	print("GSA_OTA_HIST08_CALENDAR_WINDOW_PASS 5")
	var weather: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/hist08_calendar/weather.json"))
	if weather.suite != "hist-08-rain-weather/0.1.0" or weather.source_revision != spec.source_revision \
			or weather.acceptance.size() != 4 or weather.manual_weather.size() != 5:
		return _fail("Wrong original Night of Rain weather witness.")
	for case: Dictionary in weather.acceptance:
		var startup := Calendar.setup_weather(case.before_s)
		if startup.accepted_s != case.accepted_s or not startup.raining or startup.intensity != weather.forced_intensity:
			return _fail("Wrong original rain setup for " + case.id)
	for case: Dictionary in weather.manual_weather:
		var toggle := Calendar.manual_weather(case.mission, case.active, case.now_s, case.expiry_s, case.was_raining,
			case.old_intensity)
		if toggle.locked != case.locked or toggle.raining != case.raining or toggle.intensity != case.intensity:
			return _fail("Wrong original manual weather decision for " + case.id)
	print("GSA_OTA_HIST08_RAIN_WEATHER_REFERENCE_PASS 9")
	change_scene_to_file(BRIEFING)
	await scene_changed
	var preview: Button = current_scene.get_node("Center/Content/RainDeadline")
	var back: Button = current_scene.get_node("Center/Content/Back")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not Rect2(Vector2.ZERO, root.size).encloses(preview.get_global_rect()) 				or not Rect2(Vector2.ZERO, root.size).encloses(back.get_global_rect()):
			return _fail("The new button or Back is clipped in the original briefing.")
	var screenshots := OS.get_environment("GSA_RAIN_CALENDAR_SCREENSHOTS")
	if not screenshots.is_empty() and DisplayServer.get_name() != "headless":
		if root.get_texture().get_image().save_png(screenshots.path_join("briefing.png")) != OK:
			return _fail("Could not save the original briefing witness.")
	for i in 4:
		_press(KEY_TAB)
		await process_frame
	if root.gui_get_focus_owner() != preview:
		return _fail("Keyboard cannot reach the overnight exercise.")
	_press(KEY_ENTER)
	await scene_changed
	if current_scene.scene_file_path != PRACTICE:
		return _fail("Wrong deadline practice target.")
	var choices: OptionButton = current_scene.get_node("Center/Content/Choices")
	var result: Label = current_scene.get_node("Center/Content/Result")
	if root.gui_get_focus_owner() != choices or not result.text.contains("does not restart"):
		return _fail("The default witness must demonstrate midnight.")
	for text in ["On time", "2.5% late reduction", "7.5% late reduction", "Expired"]:
		_press(KEY_ENTER)
		await process_frame
		_press(KEY_DOWN)
		await process_frame
		_press(KEY_ENTER)
		await process_frame
		if not result.text.contains(text):
			return _fail("Wrong result: " + result.text)
		var weather_message: String = current_scene.get_node("Center/Content/Weather").text
		if text == "Expired":
			if not weather_message.contains("unlocked, but it cannot reopen delivery"):
				return _fail("A weather setting must not reopen delivery.")
		elif not weather_message.contains("stays locked"):
			return _fail("The original rain commission locks its manual switch.")
		if not screenshots.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(screenshots.path_join("option-%d.png" % choices.selected)) != OK:
				return _fail("Could not save the overnight practice witness.")
	_press(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != BRIEFING:
		return _fail("Deadline practice did not return to the rain briefing.")
	print("GSA_OTA_HIST08_CALENDAR_PRACTICE_PASS")
	quit(0)

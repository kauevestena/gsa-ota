extends SceneTree
var _capture := OS.get_environment("GSA_OTA_CITY_EVENT_SCREEN")
func _initialize() -> void:
	_run.call_deferred()

func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await process_frame
	await process_frame

func _press(name: String) -> bool:
	for i in 12:
		var focus := root.gui_get_focus_owner()
		if focus != null and String(focus.name) == name:
			await _key(KEY_ENTER)
			return true
		await _key(KEY_TAB)
	printerr("Missing keyboard focus: ", name)
	quit(1)
	return false

func _scene(path: String) -> bool:
	for i in 60:
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
		await process_frame
	printerr("Scene not reached: ", path)
	quit(1)
	return false

func _run() -> void:
	root.size = Vector2i(960,540)
	var files := DirAccess.get_files_at("user://")
	var dirs := DirAccess.get_directories_at("user://")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not await _press("StoryBriefing") or not await _scene("res://campaign/story_briefing.tscn"):
		return
	if not await _press("Geopedia") or not await _scene("res://campaign/story_geopedia.tscn"):
		return
	var panel := current_scene.get_node("Center/Content")
	for i in 17:
		if not await _press("Next"):
			return
	if panel.get_node("Heading").text != "Geopédia · 18/27" or panel.get_node("ForecastResult").visible:
		printerr("Wrong city event page");quit(1);return
	for witness: String in ["120 physical seconds","Only bridge closed","leaves no route","at 120 s","0.035"]:
		if not await _press("Forecast"):
			return
		var result: Label = panel.get_node("ForecastResult")
		if not result.visible or not result.text.contains(witness):
			printerr("Missing expected city event: ",witness);quit(1);return
	for locale: String in ["en-US","pt-BR"]:
		var pt := locale == "pt-BR"
		var result: Label = panel.get_node("ForecastResult")
		if not result.visible or not result.text.contains("0,035" if pt else "0.035") \
				or not result.text.contains("21 s") or not result.text.contains("120 s") \
				or not result.text.contains("não é uma taxa de erro medida" if pt else "not a measured error rate") \
				or not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) \
				or not root.get_visible_rect().grow(-8).encloses(result.get_global_rect()) \
				or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			printerr("City event example language/layout/state mismatch");quit(1);return
		if not _capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(_capture.path_join("city-event-lifecycle-"+("pt" if pt else "en")+".png")) != OK:
				quit(1);return
		if not await _press("Language"):
			return
	if not await _press("Forecast") or not panel.get_node("ForecastResult").text.contains("120 physical seconds"):
		printerr("City event example did not wrap");quit(1);return
	print("GSA_OTA_CITY_EVENT_LIFECYCLE_UI_PASS 2")
	quit()

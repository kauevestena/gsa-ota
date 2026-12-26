extends SceneTree
var _capture := OS.get_environment("GSA_OTA_L6_SCAN_CLOCK_SCREEN")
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
	for i in 25:
		if not await _press("Next"):
			return
	if panel.get_node("Heading").text != "Geopédia · 26/27" or panel.get_node("Forecast").visible:
		printerr("Wrong LiDAR preview page");quit(1);return
	if not await _press("L4FanDiagnostic") or not await _press("RelatedArticle") or not await _press("CalmPolicyReference"):
		return
	for pt in [false,true]:
		var body: String = panel.get_node("Example").text + "\n" + panel.get_node("Explanation").text + "\n" + panel.get_node("Note").text
		for witness: String in ["20/60/120","40/120/240","32000","3200","50 ms + 1 ns","10"]:
			if not body.contains(witness):
				printerr("Missing L6 reference: ",witness);quit(1);return
		if not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			printerr("L6 reference layout/state mismatch");quit(1);return
		if not _capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(_capture.path_join("original-l6-scan-clock-"+("pt" if pt else "en")+".png")) != OK:
				quit(1);return
		if not await _press("Language"):
			return
	if not await _press("CalmPolicyReference") or not panel.get_node("Example").text.contains("65536") or not await _press("RelatedArticle") or not panel.get_node("L4FanDiagnostic").visible or panel.get_node("L4FanDiagnostic").text != "Return to LiDAR preview":
		printerr("Did not return to L4 fan");quit(1);return
	if not await _press("L4FanDiagnostic") or not panel.get_node("Example").text.contains("Kombi L4") or panel.get_node("RelatedArticle").visible:
		printerr("Did not return to LiDAR preview");quit(1);return
	print("GSA_OTA_ORIGINAL_L6_SCAN_CLOCK_UI_PASS 2")
	quit()

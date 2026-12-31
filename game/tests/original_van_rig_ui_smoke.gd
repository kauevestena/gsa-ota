extends SceneTree
var _capture := OS.get_environment("GSA_OTA_VAN_RIG_SCREEN")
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
	for i in 18:
		if not await _press("Next"):
			return
	if panel.get_node("Heading").text != "Geopédia · 19/27" or panel.get_node("Forecast").visible:
		printerr("Wrong fleet page");quit(1);return
	if not await _press("RelatedArticle"):
		return
	for pt in [false,true]:
		var body: String = panel.get_node("Example").text + "\n" + panel.get_node("Explanation").text + "\n" + panel.get_node("Note").text
		for witness: String in ["405 W","33,33 kg" if pt else "33.33 kg","3334","Gimbalina","600 m","18 m/s","Não compra" if pt else "No vehicle purchase"]:
			if not body.contains(witness):
				printerr("Missing van reference: ",witness);quit(1);return
		if not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) or files != DirAccess.get_files_at("user://") or dirs != DirAccess.get_directories_at("user://"):
			printerr("Van reference layout/state mismatch");quit(1);return
		if not _capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(_capture.path_join("original-van-rig-"+("pt" if pt else "en")+".png")) != OK:
				quit(1);return
		if not await _press("Language"):
			return
	if not await _press("RelatedArticle") or not panel.get_node("Example").text.contains("Geodetic yellow (default)"):
		printerr("Did not return to original fleet catalog");quit(1);return
	print("GSA_OTA_ORIGINAL_VAN_RIG_UI_PASS 2")
	quit()

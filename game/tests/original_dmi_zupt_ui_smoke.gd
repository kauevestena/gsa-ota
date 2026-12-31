extends SceneTree
var _capture := OS.get_environment("GSA_OTA_DMI_ZUPT_SCREEN")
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

	for i in 9:
		if not await _press("Next"):return
	if not await _press("Forecast"):return
	if not panel.get_node("Example").text.contains("DMI") or not panel.get_node("CalmPolicyReference").visible:
		printerr("Missing original DMI entry");quit(1);return
	if not await _press("CalmPolicyReference"):return
	for page in [1,2]:
		for pt in [false,true]:
			var body:String=panel.get_node("Example").text+"\n"+panel.get_node("Explanation").text+"\n"+panel.get_node("Note").text
			var witnesses: Array = (["10,05","8,04","0,10","×25"] if pt else ["10.05","8.04","0.10","×25"]) if page==1 else (["1,95","2,00","0,02","0,01"] if pt else ["1.95","2.00","0.02","0.01"])
			for witness: String in witnesses:
				if not body.contains(witness):
					printerr("Missing DMI/ZUPT witness ",witness);quit(1);return
			if not root.get_visible_rect().grow(-8).encloses(panel.get_global_rect()) or files!=DirAccess.get_files_at("user://") or dirs!=DirAccess.get_directories_at("user://"):
				printerr("DMI/ZUPT layout or state mismatch");quit(1);return
			if not _capture.is_empty() and DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(_capture.path_join("original-dmi-zupt-"+str(page)+"-"+("pt" if pt else "en")+".png"))!=OK:quit(1);return
			if not await _press("Language"):return
		if not await _press("CalmPolicyReference"):return
	if not panel.get_node("Example").text.contains("DMI observes") or not await _press("RelatedArticle") or panel.get_node("CalmPolicyReference").visible:
		printerr("Return to original DMI/IMU archive failed");quit(1);return
	if not await _press("RelatedArticle") or not await _press("Forecast") or panel.get_node("CalmPolicyReference").visible:
		printerr("Return to rack history failed");quit(1);return
	print("GSA_OTA_ORIGINAL_DMI_ZUPT_UI_PASS 4")
	quit()

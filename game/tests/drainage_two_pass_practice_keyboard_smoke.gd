extends SceneTree
const VIEW := Vector2i(960,540)
const SCENE := "res://campaign/hist_02_two_pass_practice.tscn"
var output := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = VIEW
	var before_files := DirAccess.get_files_at("user://")
	var before_dirs := DirAccess.get_directories_at("user://")
	var practice_only := "--practice-only" in OS.get_cmdline_user_args()
	if practice_only:
		change_scene_to_file(SCENE)
		await scene_changed
	else:
		change_scene_to_file("res://campaign/story_geopedia.tscn")
		await scene_changed
		await process_frame
		var geo := current_scene.get_node("Center/Content")
		if geo.get_node("DrainagePractice").visible:
			return _fail("Drainage practice exposed outside the relevant article")
		for i in 6:
			if not await _press(geo.get_node("Navigation/Next")):
				return _fail("Cannot navigate to parallax article")
		if not geo.get_node("DrainagePractice").visible or not _fits(geo):
			return _fail("Drainage practice link not visible and accessible on parallax article")
		if not await _press(geo.get_node("DrainagePractice")):
			return _fail("Cannot open drainage practice from Geopédia")
		if current_scene == null or current_scene.scene_file_path != SCENE:
			await scene_changed
	await process_frame
	var card: VBoxContainer = current_scene.get_node("Center/Content")
	if not _fits(card) or root.gui_get_focus_owner() != card.get_node("Targets/Target01"):
		return _fail("Practice layout or keyboard focus is invalid")
	for n in 12:
		if not await _press(card.get_node("Actions/Capture")):
			return _fail("Cannot capture first pass")
		if not await _press(card.get_node("Actions/Next")):
			return _fail("Cannot select next drain")
	if not card.get_node("Status").text.contains("12/12") or not card.get_node("Status").text.contains("device 12"):
		return _fail("Unexpected first pass counts")
	if not await _press(card.get_node("Actions/Review")) or not card.get_node("Report").text.contains("0/12"):
		return _fail("Pending photo entered protected review")
	if not await _press(card.get_node("Actions/Offload")) or not await _press(card.get_node("Actions/Review")):
		return _fail("First offload/review failed")
	if not card.get_node("Report").text.contains("0/12") or not card.get_node("Status").text.contains("protected 12"):
		return _fail("Single-view review invented depth")
	await _capture("drain-practice-first-en")
	if not await _press(card.get_node("Navigation/Language")) or not _fits(card):
		return _fail("Portuguese layout not usable")
	await _capture("drain-practice-first-pt")
	if not await _press(card.get_node("Stations/Opposite")):
		return _fail("Cannot switch station")
	for n in 12:
		if not await _press(card.get_node("Actions/Capture")) or not await _press(card.get_node("Actions/Next")):
			return _fail("Opposite pass keyboard input failed")
	if not await _press(card.get_node("Actions/Review")) or not card.get_node("Report").text.contains("0/12"):
		return _fail("Pending second pass entered review")
	if not await _press(card.get_node("Actions/Offload")) or not await _press(card.get_node("Actions/Review")):
		return _fail("Second offload/review failed")
	if not card.get_node("Report").text.contains("12/12") or not card.get_node("Status").text.contains("Protegidas 24".to_lower()) or not _fits(card):
		return _fail("Protected repeated review did not resolve twelve: "+card.get_node("Status").text)
	await _capture("drain-practice-both-pt")
	if not await _press(card.get_node("Navigation/Language")) or not _fits(card):
		return _fail("English final layout not usable")
	await _capture("drain-practice-both-en")
	if before_files != DirAccess.get_files_at("user://") or before_dirs != DirAccess.get_directories_at("user://"):
		return _fail("Practice created persistent data")
	if not await _press(card.get_node("Navigation/Reset")) or not card.get_node("Status").text.contains("0/12"):
		return _fail("Reset did not clear exercise")
	for i in 3:
		if not await _press(card.get_node("Actions/Capture")):
			return _fail("Cannot record clear practice view")
	if not await _press(card.get_node("Actions/Rejected")) or not await _press(card.get_node("Actions/Offload")):
		return _fail("Cannot offload rejected sample")
	if not await _press(card.get_node("Stations/Opposite")) or not await _press(card.get_node("Actions/Capture")):
		return _fail("Cannot prepare pending opposite view")
	if not await _press(card.get_node("Actions/Review")) or not card.get_node("Report").text.contains("3/4 usable (75.0%)"):
		return _fail("Default review fraction did not retain rejected sample")
	if not await _press(card.get_node("Actions/Prune")) or not card.get_node("Report").text.contains("3/3 usable (100.0%)") \
			or not card.get_node("Report").text.contains("0/12") or not _fits(card):
		return _fail("Pruning created geometry or changed protected scope")
	await _capture("drain-practice-recipe-en")
	if not await _press(card.get_node("Navigation/Language")) or not card.get_node("Report").text.contains("3/3 utilizáveis (100.0%)") or not _fits(card):
		return _fail("Portuguese recipe report changed the evidence")
	await _capture("drain-practice-recipe-pt")
	if not await _press(card.get_node("Navigation/Language")) or not await _press(card.get_node("Actions/Review")) \
			or not card.get_node("Report").text.contains("3/4 usable (75.0%)"):
		return _fail("Returning to all did not restore default fraction")
	if not await _press(card.get_node("Navigation/Reset")):
		return _fail("Cannot reset recipe exercise")
	print("GSA_OTA_HIST02_PRACTICE_RECIPE_KEYBOARD_PASS 3 4")
	if not practice_only:
		if not await _press(card.get_node("Navigation/Language")) or not await _press(card.get_node("Navigation/Back")):
			return _fail("Cannot return to Geopédia")
		if current_scene == null or current_scene.scene_file_path != "res://campaign/story_geopedia.tscn":
			await scene_changed
		await process_frame
		var geo := current_scene.get_node("Center/Content")
		if not geo.get_node("DrainagePractice").visible or not geo.get_node("DrainagePractice").text.begins_with("Praticar") \
				or has_meta("drainage_practice_return"):
			return _fail("Practice did not return to the same article and language")
		if before_files != DirAccess.get_files_at("user://") or before_dirs != DirAccess.get_directories_at("user://"):
			return _fail("Navigation produced persistent state")
	print("GSA_OTA_HIST02_DRAINAGE_PRACTICE_KEYBOARD_PASS 12 24")
	quit(0)


func _fits(card: Control) -> bool:
	var rect := root.get_visible_rect().grow(-12)
	if not rect.encloses(card.get_global_rect()):
		return false
	for child: Control in card.find_children("*", "Control", true, false):
		if child.visible and not rect.encloses(child.get_global_rect()):
			return false
	return true


func _press(button: Button) -> bool:
	for i in 36:
		if root.gui_get_focus_owner() == button:
			_key(KEY_ENTER)
			await process_frame
			return true
		_key(KEY_TAB)
		await process_frame
	return false


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _capture(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image != null and not image.is_empty():
		image.save_png(output.path_join(name+".png"))


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

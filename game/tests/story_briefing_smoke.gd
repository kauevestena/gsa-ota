extends SceneTree
## Drives the ordinary title, the optional briefing and the unchanged
## Ordinary/Calm training entry through keyboard events.

const TITLE := "res://Title.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
const TRAINING := "res://training/training.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not await _open(TITLE):
		_fail("Could not open title")
		return
	var before := DirAccess.get_files_at("user://")
	var street: Button = current_scene.get_node("Center/Content/Street")
	if not street.has_focus():
		_fail("Depot Quarter must retain launch focus")
		return
	for expected: String in ["Ordinary", "Calm", "StoryBriefing"]:
		await _tap(KEY_TAB)
		var focused := root.gui_get_focus_owner()
		if focused == null or focused.name != expected:
			_fail("Unexpected title tab stop: %s" % expected)
			return
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Title keyboard route did not open the briefing")
		return
	var page := current_scene.get_node("Center/Content")
	if not page.get_node("Premise").text.contains("Gimbalina") or \
			not page.get_node("MissionTitle").text.contains("HIST-01") or \
			not page.get_node("Status").text.contains("not yet playable") or \
			not page.get_node("Back").has_focus():
		_fail("Briefing must describe canonical content and focus its only action")
		return
	await process_frame
	for child: Control in page.get_children():
		if not root.get_visible_rect().encloses(child.get_global_rect()):
			_fail("Briefing item outside the viewport: %s" % child.name)
			return
		if child is BaseButton and child.name not in ["Back", "Recon"]:
			_fail("The briefing cannot offer enrollment or settlement")
			return
	await _tap(KEY_ESCAPE)
	if not await _wait_for(TITLE) or not current_scene.get_node("Center/Content/Street").has_focus():
		_fail("Escape did not return to the default title focus")
		return
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		_fail("Could not reopen briefing")
		return
	await _tap(KEY_ENTER)
	if not await _wait_for(TITLE):
		_fail("Could not activate the briefing's focused Back button")
		return
	if DirAccess.get_files_at("user://") != before:
		_fail("Opening a briefing must not create a save")
		return
	for variant: String in ["ordinary", "calm"]:
		await _tap(KEY_TAB)
		if variant == "calm":
			await _tap(KEY_TAB)
		await _tap(KEY_ENTER)
		if not await _wait_for(TRAINING) or get_meta("survey_profile", "") != variant:
			_fail("Practice route changed for %s" % variant)
			return
		if not await _open(TITLE):
			_fail("Could not return to title for the next practice route")
			return
	print("GSA_OTA_STORY_BRIEFING_PASS")
	quit()


func _open(path: String) -> bool:
	return change_scene_to_file(path) == OK and await _wait_for(path)


func _wait_for(path: String) -> bool:
	for tick in range(15):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	var released := event.duplicate() as InputEventKey
	released.pressed = false
	Input.parse_input_event(released)
	await process_frame


func _fail(message: String) -> void:
	printerr("Story briefing smoke: " + message)
	quit(1)

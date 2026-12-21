extends SceneTree

const STORY := "res://campaign/story_briefing.tscn"
const NOTES := "res://campaign/regional_landmark_notes.tscn"
const DRILL := "res://campaign/landmark_occupation_drill.tscn"
const FIXTURE := "res://campaign/survey_landmark_occupation_cases.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	TranslationServer.set_locale("en_US")
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("StoryBriefing").grab_focus()
	await _tap(KEY_ENTER)
	if not await _wait(STORY):
		_fail("Title did not open the Story briefing"); return
	for i in 3:
		await _tap(KEY_TAB)
	if root.gui_get_focus_owner().name != "RegionalNotes":
		_fail("Regional notes no longer reachable by keyboard"); return
	await _tap(KEY_ENTER)
	if not await _wait(NOTES):
		_fail("Story did not open Regional landmarks"); return
	var save_files := _files()
	await _tap(KEY_TAB, true)
	if root.gui_get_focus_owner().name != "LandmarkDrill":
		_fail("Shift+Tab from Regional Back did not focus the new drill"); return
	await _tap(KEY_ENTER)
	if not await _wait(DRILL):
		_fail("Regional landmarks did not open the drill"); return
	var scene: Control = current_scene
	var card := scene.get_node("Center/Content")
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if fixture.cases.size() != 9 or root.gui_get_focus_owner().name != "Yes":
		_fail("Expected nine prepared examples with a focused first response"); return
	for row: Dictionary in fixture.cases:
		var result: Dictionary = scene._evaluate(row)
		var expected: Dictionary = row.expected.duplicate()
		expected.reward_coords = int(expected.reward_coords)
		if result != expected:
			_fail("Mismatched original prepared result for " + row.id); return
	# First case is 4.99 s: accepting is wrong, rejecting is right.
	await _tap(KEY_ENTER)
	if not card.get_node("Feedback").text.begins_with("Not quite. Rejected."):
		_fail("First incorrect prediction did not explain the short hold"); return
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not card.get_node("Feedback").text.begins_with("Correct. Rejected."):
		_fail("Correct rejection did not confirm the result"); return
	var next: Button = card.get_node("Navigation/Next")
	var language: Button = card.get_node("Navigation/Language")
	next.grab_focus()
	await _tap(KEY_ENTER)
	await _tap(KEY_ENTER)
	if scene._case != 2 or not card.get_node("Data").text.contains("4.0000 m") \
			or not card.get_node("Data").text.contains("E and N") or card.get_node("Feedback").text != "":
		_fail("The horizontal edge example did not preserve its question"); return
	card.get_node("Answers/Yes").grab_focus()
	await _tap(KEY_ENTER)
	if not card.get_node("Feedback").text.contains("25 Coords once"):
		_fail("The inclusive edge did not explain the original one-time reward"); return
	language.grab_focus()
	await _tap(KEY_ENTER)
	if scene._case != 2 or not card.get_node("Feedback").text.contains("uma única vez") \
			or not card.get_node("Note").text.contains("Não altera"):
		_fail("Portuguese switch lost the selected test or answer"); return
	next.grab_focus()
	for i in 5:
		await _tap(KEY_ENTER)
	card.get_node("Answers/Yes").grab_focus()
	await _tap(KEY_ENTER)
	if scene._case != 7 or not card.get_node("Feedback").text.contains("não paga duas vezes"):
		_fail("Eligible repeat must distinguish validation from a second payment"); return
	await process_frame
	for child: Control in card.find_children("*", "Control", true, false):
		if not root.get_visible_rect().grow(-12).encloses(child.get_global_rect()):
			_fail("Clipped prepared occupation control: " + str(child.name)); return
	if DisplayServer.get_name() != "headless":
		await _picture("repeat-pt")
		card.get_node("Navigation/Previous").grab_focus()
		for unused in 5:
			await _tap(KEY_ENTER)
		card.get_node("Navigation/Language").grab_focus()
		await _tap(KEY_ENTER)
		if scene._case != 2 or card.get_node("Feedback").text != "":
			_fail("Native edge preview did not reset the answer"); return
		await _picture("edge-unanswered-en")
		card.get_node("Answers/Yes").grab_focus()
		await _tap(KEY_ENTER)
		await _picture("edge-correct-en")
	await _tap(KEY_ESCAPE)
	if not await _wait(NOTES) or root.gui_get_focus_owner().name != "Back" or _files() != save_files:
		_fail("Returning from the drill changed saves or lost Regional Back focus"); return
	print("GSA_OTA_ORIGINAL_LANDMARK_DRILL_PASS 9")
	print("GSA_OTA_PRIVATE_LANDMARK_DRILL_NATIVE_PASS 3")
	quit()


func _files() -> PackedStringArray:
	var files := DirAccess.get_files_at("user://")
	files.sort()
	var inventory := PackedStringArray()
	for file: String in files:
		inventory.append(file + ":" + FileAccess.get_sha256("user://" + file))
	return inventory


func _wait(path: String) -> bool:
	for i in 30:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
	return false


func _tap(key: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.shift_pressed = shift
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

func _picture(label: String) -> void:
	var folder := OS.get_environment("GSA_PRIVATE_DRILL_PICTURES")
	if folder.is_empty():
		_fail("Missing dedicated picture directory"); return
	# Static menu rendering may idle between inputs; request a redraw and
	# await its native completion before reading the actual game window.
	await process_frame
	RenderingServer.force_draw()
	var shot := root.get_texture().get_image()
	if shot == null or shot.get_size() != Vector2i(960, 540) or shot.save_png(folder.path_join(label + ".png")) != OK:
		_fail("Could not preserve " + label)

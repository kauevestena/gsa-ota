extends SceneTree

const Practice = preload("res://campaign/golden_egg_practice.gd")
const SCENE := "res://campaign/story_briefing.tscn"

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	if DisplayServer.get_name() == "headless":
		_fail("This witness needs native rendering")
		return
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.SOURCE))
	var results := Practice.evaluate(fixture)
	if results.size() != 10:
		_fail("Exactly ten shared cases are required")
		return
	for index in results.size():
		var expected: Dictionary = fixture.cases[index].expected
		var actual: Dictionary = results[index]
		if actual.id != fixture.cases[index].id:
			_fail("Original step identity changed")
			return
		for key: String in expected:
			var value: Variant = expected[key]
			if (value is Array and JSON.stringify(value) != JSON.stringify(actual.get(key))) \
					or (not value is Array and value != actual.get(key)):
				_fail("%s %s differs from the pinned recipe" % [actual.id, key])
				return
	results[0].active_ids.clear()
	if Practice.evaluate(fixture)[0].active_ids.size() != 5:
		_fail("Replaying must not keep previous results")
		return
	var invalid := fixture.duplicate(true)
	invalid.cases[2].op = "unknown"
	if not Practice.evaluate(invalid).is_empty():
		_fail("Invalid prepared data must not partially replay")
		return
	print("GSA_OTA_ORIGINAL_GOLDEN_EGG_REPLAY_PASS 10")

	TranslationServer.set_locale("en")
	change_scene_to_file(SCENE)
	await scene_changed
	await process_frame
	if not await _frame("story"):
		return
	var button := current_scene.get_node("Center/Content/StoryExamples/GoldenEggPractice") as Button
	var focused := await _focus(button)
	if not focused:
		_fail("The Story entry must be reachable via Tab")
		return
	_key(KEY_ENTER)
	await scene_changed
	await process_frame
	var content := current_scene.get_node("Center/Content")
	if not await _frame("closure-en"):
		return
	if not _focus_name("Zero"):
		_fail("Practice must start on its answer controls")
		return
	_key(KEY_ENTER)
	await process_frame
	if not "The egg stays unclaimed" in content.get_node("Feedback").text:
		_fail("Blocked egg should remain unclaimed")
		return
	if not await _focus(content.get_node("Navigation/Next")):
		_fail("Next was not keyboard reachable")
		return
	_key(KEY_ENTER)
	await process_frame
	if not await _focus(content.get_node("Answers/Ten")):
		_fail("Second answer was not keyboard reachable")
		return
	_key(KEY_ENTER)
	await process_frame
	if not "10 Coords" in content.get_node("Feedback").text:
		_fail("The first eligible original pickup should pay ten")
		return
	if not await _focus(content.get_node("Navigation/Language")):
		_fail("Language control was not keyboard reachable")
		return
	_key(KEY_ENTER)
	await process_frame
	if not "Exercício simulado" in content.get_node("Note").text or not "Resposta correta" in content.get_node("Feedback").text:
		_fail("Retain the answer when switching languages")
		return
	for label: String in ["A coleta salva", "É um novo ovo"]:
		if not await _focus(content.get_node("Navigation/Next")):
			_fail("Could not reach the next prepared example")
			return
		_key(KEY_ENTER)
		await process_frame
		if not await _focus(content.get_node("Answers/Zero" if label.begins_with("A ") else "Answers/Ten")):
			_fail("Could not reach the expected award control")
			return
		_key(KEY_ENTER)
		await process_frame
		if not label in content.get_node("Feedback").text or not "Resposta correta" in content.get_node("Feedback").text:
			_fail("The award and reasoning must survive navigation")
			return
	if not await _frame("nextday-pt"):
		return
	_key(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != SCENE:
		_fail("Escape must return to Story")
		return
	print("GSA_OTA_GOLDEN_EGG_PRACTICE_KEYBOARD_PASS")
	print("GSA_OTA_PRIVATE_GOLDEN_EGG_NATIVE_PASS 3")
	quit()


func _frame(label: String) -> bool:
	var region := root.get_visible_rect().grow(-12)
	var layout := current_scene.get_node("Center/Content")
	for widget: Control in layout.find_children("*", "Control", true, false):
		if widget.is_visible_in_tree() and widget.size != Vector2.ZERO and not region.encloses(widget.get_global_rect()):
			_fail("Visible widget outside native viewport: %s" % widget.name)
			return false
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("GSA_PRIVATE_GOLDEN_EGG_PICTURES")
	var frame := root.get_texture().get_image()
	if output.is_empty() or frame == null or frame.get_size() != Vector2i(960, 540) 			or frame.save_png(output.path_join(label + ".png")) != OK:
		_fail("Missing full native frame for " + label)
		return false
	return true


func _focus(target: Control) -> bool:
	for _attempt in 14:
		if root.gui_get_focus_owner() == target:
			return true
		_key(KEY_TAB)
		await process_frame
	return false


func _focus_name(wanted: StringName) -> bool:
	return root.gui_get_focus_owner() != null and root.gui_get_focus_owner().name == wanted


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)


func _fail(why: String) -> void:
	push_error(why)
	quit(1)

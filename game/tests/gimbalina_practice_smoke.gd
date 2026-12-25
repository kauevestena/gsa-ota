extends SceneTree
const Practice = preload("res://campaign/gimbalina_practice.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	TranslationServer.set_locale("en")
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Practice.SOURCE))
	var result := Practice.replay(fixture)
	var count := 0
	for example: Dictionary in fixture.cases:
		var rows: Dictionary = result.get(example.id, {})
		for row: Dictionary in example.steps:
			var actual: Dictionary = rows.get(row.id, {})
			if not _expect(actual.size() == row.expected.size(), row.id + " missing state"):
				return
			for key: String in row.expected:
				if not _expect(actual.get(key) == row.expected[key], row.id + " changed " + key):
					return
			count += 1
	if not _expect(count == 21, "Expected all 21 prepared states"):
		return
	var before := DirAccess.get_files_at("user://")
	change_scene_to_file(Practice.BACK)
	await scene_changed
	await process_frame
	var entry := current_scene.get_node("Center/Content/StoryExamples/GimbalinaPractice") as Button
	if not _expect(await _focus(entry) and root.get_visible_rect().encloses(entry.get_global_rect()), "Story entry out of view"):
		return
	_key(KEY_ENTER)
	await scene_changed
	await process_frame
	var card := current_scene.get_node("Center/Content") as Control
	var example_label := card.get_node("Example") as Label
	if not _expect("70 to 40" in example_label.text and "0.25 s" in example_label.text, "Corn boundary not displayed"):
		return
	var subtitle := card.get_node("Subtitle") as Label
	var toggle := card.get_node("SubtitleToggle") as Button
	if not _expect(not subtitle.visible and await _focus(toggle), "Subtitle must be optional and reachable"):
		return
	_key(KEY_ENTER)
	await process_frame
	if not _expect(subtitle.visible and subtitle.text.ends_with(Practice.VOICE.data.cue.text["en-US"])
			and "read-only" in subtitle.text and "70 to 40" in example_label.text
			and root.get_visible_rect().encloses(subtitle.get_global_rect()), "Original subtitle changed the corn example"):
		return
	for pair: Array in [["Options/Retreat", "5 consecutive seconds"], ["Options/Office", "unharmed at 0 stress"],
			["Language", "volta ilesa"]]:
		if not _expect(await _focus(card.get_node(pair[0])), "Control not reachable: " + pair[0]):
			return
		_key(KEY_ENTER)
		await process_frame
		if not _expect(pair[1] in example_label.text, "Incorrect result for " + pair[0]):
			return
	if not _expect(root.get_visible_rect().encloses(card.get_global_rect()), "Portuguese text overflowed"):
		return
	if not _expect(subtitle.visible and subtitle.text.ends_with(Practice.VOICE.data.cue.text["pt-BR"])
			and "somente leitura" in subtitle.text and await _focus(toggle), "Localized original subtitle missing"):
		return
	_key(KEY_ENTER)
	await process_frame
	if not _expect(not subtitle.visible and "volta ilesa" in example_label.text, "Hiding subtitle changed Office practice"):
		return
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/park_sprint/head_attitude.json"))
	var attitude := {}
	for c: Dictionary in original.attitude:
		attitude[c.id] = c
	var bank := {}
	for c: Dictionary in original.bank:
		bank[c.id] = c
	var head_rows := Practice.attitude_examples()
	var bank_rows := Practice.bank_examples()
	if not _expect(head_rows.size() == 4 and bank_rows.size() == 4, "Need four original attitude and bank examples"):
		return
	for c: Dictionary in head_rows:
		var expect: Dictionary = attitude[c.id]
		if not _expect(c.stress == expect.stress and c.steady == expect.steady
				and absf(deg_to_rad(c.body[0]) - expect.body[0]) < 1e-10
				and absf(deg_to_rad(c.body[1]) - expect.body[1]) < 1e-10
				and absf(c.head[0] - expect.residual[0]) < 1e-10
				and absf(c.head[1] - expect.residual[1]) < 1e-10, c.id):
			return
	for c: Dictionary in bank_rows:
		if not _expect(absf(c.roll - bank[c.id].expected_roll) < 1e-10, c.id):
			return
	for pair in [
		["Options/Attitude", "5° por eixo", "+6.5, +0.0)°: instável"],
		["Options/Bank", "giro de +2°", "+8.02°"],
		["Language", "+2° turn", "+11.77°"],
		["Options/Attitude", "5° per axis", "+4.0, -4.0)°: steady"],
	]:
		if not _expect(await _focus(card.get_node(pair[0])), "Missing attitude/bank control"):
			return
		_key(KEY_ENTER)
		await process_frame
		if not _expect(pair[1] in example_label.text and pair[2] in example_label.text
				and root.get_visible_rect().encloses(card.get_global_rect()), "Incorrect or clipped attitude/bank example"):
			return
	print("GSA_OTA_GIMBALINA_ATTITUDE_BANK_PRACTICE_PASS 8 2")
	_key(KEY_ESCAPE)
	await scene_changed
	if not _expect(current_scene.scene_file_path == Practice.BACK and DirAccess.get_files_at("user://") == before, "Changed save or return route"):
		return
	print("GSA_OTA_GIMBALINA_PRACTICE_KEYBOARD_PASS 21")
	print("GSA_OTA_GIMBALINA_ORIGINAL_SUBTITLE_PASS 2")
	quit()


func _focus(target: Control) -> bool:
	for attempt in 24:
		if root.gui_get_focus_owner() == target:
			return true
		_key(KEY_TAB)
		await process_frame
	return false


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _expect(valid: bool, explanation: String) -> bool:
	if not valid:
		push_error(explanation)
		quit(1)
	return valid

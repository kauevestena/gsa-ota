extends SceneTree
## Drives production scenes through their buttons and keyboard actions. No
## injected observations, pose setters, direct delivery, or test save path.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var test_root := OS.get_environment("GSA_OTA_TEST_DATA")
	if test_root.is_empty() or test_root != OS.get_environment("XDG_DATA_HOME") \
			or not FileAccess.file_exists(test_root.path_join(".ota-depot-test-marker")):
		return _fail("Use the verifier to run the depot smoke with isolated saves")
	var resume_only := OS.get_cmdline_user_args().has("--resume-only")
	if change_scene_to_file("res://Title.tscn") != OK:
		return _fail("Title could not open")
	await scene_changed
	for profile in ["Ordinary", "Calm"]:
		current_scene.get_node("Center/Content/" + profile).pressed.emit()
		await scene_changed
		await physics_frame
		if resume_only:
			if not _expect("Coverage", "12/12") or not _expect("Wallet", "400 Coords"):
				return
			await _tap(KEY_ENTER)
			if not _expect("Status", "Already delivered") or not _expect("Wallet", "400 Coords"):
				return
			await _back_to_title()
			print("GSA_OTA_DEPOT_REOPENED ", profile)
			continue
		if not _expect("Coverage", "0/12"):
			return
		if profile == "Ordinary":
			var obstacle := ProjectSettings.globalize_path("user://depot-ordinary.json")
			if DirAccess.make_dir_absolute(obstacle) != OK:
				return _fail("Could not set up disposable write rejection")
			await _tap(KEY_SPACE)
			if not _expect("Status", "Capture could not be saved") or not _expect("Coverage", "0/12"):
				return
			if DirAccess.remove_absolute(obstacle) != OK:
				return _fail("Could not clear disposable write rejection")
		await _tap(KEY_SPACE)
		for _view in range(4):
			await _roll(KEY_D, 30)
			await _tap(KEY_SPACE)
		await _tap(KEY_Q)
		if not _expect("Coverage", "6/12 m² covered  ·  3/3 features") or not _expect("QC", "Coverage incomplete"):
			return
		if not _expect("Panel0", "A  □ □ / ■ ■"):
			return
		await _tap(KEY_ENTER)
		if not _expect("Status", "Delivery refused") or not _expect("Wallet", "Ledger: 0 Coords"):
			return
		await _back_to_title()
		current_scene.get_node("Center/Content/" + profile).pressed.emit()
		await scene_changed
		if not _expect("Status", "Survey restored") or not _expect("Coverage", "6/12"):
			return
		await _roll(KEY_D, 60)
		await _roll(KEY_S, 200)
		await _tap(KEY_SPACE)
		if not _expect("Coverage", "12/12") or not _expect("QC", "0.030 m"):
			return
		await _tap(KEY_ENTER)
		if not _expect("Status", "Delivery accepted") or not _expect("Wallet", "400 Coords"):
			return
		await _back_to_title()
		current_scene.get_node("Center/Content/" + profile).pressed.emit()
		await scene_changed
		await _tap(KEY_ENTER)
		if not _expect("Status", "Already delivered") or not _expect("Wallet", "400 Coords"):
			return
		await _back_to_title()
		print("GSA_OTA_DEPOT_PASS ", profile)
	quit()


func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(key: Key) -> void:
	await _roll(key, 2)


func _roll(key: Key, frames: int) -> void:
	await physics_frame
	_key(key, true)
	for _frame in range(frames):
		await physics_frame
	_key(key, false)
	await physics_frame
	await physics_frame


func _back_to_title() -> void:
	await physics_frame
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)


func _expect(name: String, expected: String) -> bool:
	var label := current_scene.find_child(name, true, false) as Label
	if label != null and expected in label.text:
		return true
	_fail("%s expected %s, got %s" % [name, expected, label.text if label else "<missing>"])
	return false


func _fail(message: String) -> void:
	if not _failed:
		_failed = true
		push_error(message)
		quit(1)

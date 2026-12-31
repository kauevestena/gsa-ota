extends SceneTree
## Actual walking input, without directly placing a player, gaze, or camera.

const Walker := preload("res://street/walker.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for turn: Key in [KEY_D, KEY_A, KEY_S]:
		for walk: bool in [false, true]:
			if not await _check_turn(turn,walk):
				return
	print("GSA_OTA_PLAYER_TURN_LOOK_PASS")
	quit()


func _check_turn(turn: Key, walk: bool) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var avatar = walker._avatar
	if walk:
		_key(KEY_SHIFT,true)
	_key(KEY_W,true)
	for i in range(61):
		await physics_frame
	_key(KEY_W,false)
	var goal: float = -PI / 2.0 if turn == KEY_D else (PI / 2.0 if turn == KEY_A else PI)
	_key(turn,true)
	var leading := 0
	var peak := 0.0
	var chest_peak := 0.0
	var gaze_before_shoulders := false
	var direction := -1.0 if turn == KEY_D else 1.0
	for i in range(34):
		await physics_frame
		var twist: float = avatar.applied_glance_chest
		var angle: float = avatar._head_pivot.rotation.y + twist
		chest_peak = maxf(chest_peak, absf(twist))
		if absf(angle) > 0.04 and absf(twist) < absf(angle) * 0.22:
			gaze_before_shoulders = true
		if absf(twist) > 0.09 or (absf(angle) > 0.08 and twist * angle < 0.0):
			return _fail("The upper body exceeded the small follow-through or turned away")
		peak = maxf(peak,absf(angle))
		if absf(angle) > 0.015:
			var body_error := absf(angle_difference(avatar.rotation.y, goal))
			var gaze_error := absf(angle_difference(avatar.rotation.y + angle, goal))
			if turn != KEY_S and gaze_error < body_error and angle * direction > 0.0:
				leading += 1
	_key(turn,false)
	if walk:
		_key(KEY_SHIFT,false)
	if turn == KEY_S:
		if peak > 0.001 or chest_peak > 0.001:
			return _fail("The head must not add a late turn to a reversal")
	elif leading < 4 or peak < 0.13 or peak > 0.281 or chest_peak < 0.04 or not gaze_before_shoulders:
		return _fail("A walking corner should lead, then settle, without overtwisting the neck")
	if absf(avatar._head_pivot.rotation.y) > 0.001 or absf(avatar.applied_glance_chest) > 0.001 or not walker.is_on_floor():
		return _fail("The corner did not return to neutral gaze on the original ground")
	print("Surveyor turn gaze %s pace=%s frames=%d max=%.3f" % [OS.get_keycode_string(turn),walk,leading,peak])
	return true


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false

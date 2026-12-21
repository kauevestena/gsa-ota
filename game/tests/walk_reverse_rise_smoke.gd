extends "res://tests/walk_reverse_release_smoke.gd"

## A released walk stance can move the visible chest without adding a step.
func _run() -> void:
	for case in [[66, KEY_S, 0.025], [67, KEY_S, 0.025], [68, KEY_S, 0.025],
			[67, KEY_W, 0.00308], [67, KEY_A, 0.03913], [67, KEY_D, 0.03913]]:
		if not await _check_rise(case[0], case[1], case[2]):
			return
	unload_current_scene()
	for tick in 4:
		await process_frame
	print("GSA_OTA_WALK_REVERSE_RISE_PASS 6")
	quit()


func _check_rise(phase: int, next: Key, limit: float) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		_fail("Street lost keyboard focus")
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var w := current_scene.get_node("Walker") as Walker
	var camera := root.get_camera_3d()
	w.global_position = Vector3(-24.0, 0.902, 10.0)
	for tick in 18:
		await physics_frame
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	for tick in phase:
		await physics_frame
	if next != KEY_W:
		_key(KEY_W, false)
		_key(next, true)
	var a := w._avatar
	var previous := a._head_pivot.global_position.y
	var peak := 0.0
	for tick in 16:
		await physics_frame
		var now := a._head_pivot.global_position.y
		peak = maxf(peak, absf(now - previous))
		previous = now
		var hem := a._waist_rig.to_global(a._waist_rig.get_bone_pose(1).origin)
		if not w.is_on_floor() or camera != root.get_camera_3d() \
				or hem.distance_to(a._leg_rig.global_position) > 0.0002:
			_fail("The blended hem must follow the original pelvis")
			return false
	_key(next, false)
	_key(KEY_SHIFT, false)
	if (peak < 0.007 or peak > limit) if next == KEY_S else absf(peak - limit) > 0.002:
		_fail("Visible torso rise escaped its expected motion: %d, %d, %.3f m" % [phase, next, peak])
		return false
	return true

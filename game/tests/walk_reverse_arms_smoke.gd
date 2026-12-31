extends "res://tests/walk_reverse_release_smoke.gd"

## The relaxed walk may lose its old support during a reversal. Check the
## authored shoulder/elbow release, while the existing tests still check shoes.

func _run() -> void:
	for scenario in [[66, KEY_S, 0.095], [67, KEY_S, 0.095], [68, KEY_S, 0.095],
			[67, KEY_W, 0.03995], [67, KEY_A, 0.09884], [67, KEY_D, 0.10360]]:
		if not await _verify_turn(scenario[0], scenario[1], scenario[2]):
			return
	unload_current_scene()
	for tick in 4:
		await process_frame
	print("GSA_OTA_WALK_REVERSE_ARMS_PASS 6")
	quit()


func _verify_turn(phase: int, next: Key, limit: float) -> bool:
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
	var previous := _palms(w)
	if next != KEY_W:
		_key(KEY_W, false)
		_key(next, true)
	var peak := 0.0
	var presented_release := 0
	for tick in 16:
		await physics_frame
		var now := _palms(w)
		for side in 2:
			var wrong_side := now[side].x >= -0.15 if side == 0 else now[side].x <= 0.15
			if wrong_side or not w.is_on_floor() or camera != root.get_camera_3d():
				_fail("An arm crossed the waist or the walking route lost its ground or camera")
				return false
			peak = maxf(peak, now[side].distance_to(previous[side]))
		if w._walk_reverse_time > 0.0 and w._display_walk_weight > w._pace_pose_strength + 0.01:
			presented_release += 1
		previous = now
	_key(next, false)
	_key(KEY_SHIFT, false)
	# Straight and quarter-turn stock maxima are not the reversal limits.
	var unexpected := peak > limit if next == KEY_S else absf(peak - limit) > 0.002
	if unexpected or (presented_release > 0) != (next == KEY_S):
		_fail("Relaxed arm release exceeded its scope: %d, %d, %.3f m" % [phase, next, peak])
		return false
	return true


func _palms(w: Walker) -> Array[Vector3]:
	var a := w._avatar
	return [a.to_local(a.wheel_palm_position(0)), a.to_local(a.wheel_palm_position(1))]

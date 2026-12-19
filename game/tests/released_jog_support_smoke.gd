extends "res://tests/drive_loop_smoke.gd"

const Walker := preload("res://street/walker.gd")


func _run() -> void:
	if not await _check_cut(KEY_A) or not await _check_cut(KEY_D):
		_fail("A sharp diagonal turn must lift the released boot without changing the other plant.")
		return
	print("GSA_OTA_RELEASED_JOG_SUPPORT_PASS")
	if not await _check_cut(KEY_A, false) or not await _check_cut(KEY_D, false):
		_fail("A quarter-turn must keep the released boot's lift inside the visual travel limit.")
		return
	print("GSA_OTA_RELEASED_JOG_QUARTER_TURN_PASS")
	quit()


func _check_cut(side: Key, diagonal := true) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var actor := walker._avatar
	_key(KEY_W, true)
	for frame in 159:
		await physics_frame
	var before: Array[Transform3D] = [actor._shoes[0].global_transform, actor._shoes[1].global_transform]
	var used := false
	var clear := true
	var peak := 0.0
	_key(KEY_W, false)
	if diagonal:
		_key(KEY_S, true)
	_key(side, true)
	for frame in 22:
		await physics_frame
		clear = clear and not walker.is_on_wall()
		for foot in 2:
			var current: Transform3D = actor._shoes[foot].global_transform
			var age: int = walker._release_pose_age[foot]
			used = used or age > 0
			if age > 0:
				clear = clear and not walker._shoe_held[foot]
			for edge: Vector3 in [Walker.PACE_RELEASE_HEEL, Walker.PACE_RELEASE_TOE]:
				var p := current * edge
				peak = maxf(peak, p.distance_to(before[foot] * edge))
				clear = clear and p.y >= actor.global_position.y - 0.002
			before[foot] = current
	_key(side, false)
	if diagonal:
		_key(KEY_S, false)
	return used and clear and peak <= (0.335 if diagonal else 0.300)

extends "res://tests/drive_loop_smoke.gd"

const Walker := preload("res://street/walker.gd")
const MAX_STEP := 0.375


func _run() -> void:
	for example: Array in [[157, KEY_S, false, true], [172, KEY_D, false, true],
			[172, KEY_A, false, true], [157, KEY_W, false, false], [157, KEY_S, true, false]]:
		if not await _pivot(int(example[0]), int(example[1]), bool(example[2]), bool(example[3])):
			_fail("Unexpected late-jog boot travel, pavement clearance or pose scope: " + str(example))
			return
	print("GSA_OTA_LATE_JOG_PIVOT_PASS")
	quit()


func _pivot(runup: int, direction: Key, walk: bool, expect_pose: bool) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var actor := walker._avatar
	_key(KEY_SHIFT, walk)
	_key(KEY_W, true)
	for tick in runup:
		await physics_frame
	var previous: Array[Transform3D] = [actor._shoes[0].global_transform, actor._shoes[1].global_transform]
	var used := false
	var peak := 0.0
	var clear := true
	_key(KEY_W, false)
	_key(direction, true)
	for tick in 22:
		await physics_frame
		clear = clear and not walker.is_on_wall()
		var active := walker._late_pivot_boot_mask
		used = used or active != 0
		for side in 2:
			var current: Transform3D = actor._shoes[side].global_transform
			for edge: Vector3 in [Walker.PACE_RELEASE_HEEL, Walker.PACE_RELEASE_TOE]:
				var point := current * edge
				peak = maxf(peak, point.distance_to(previous[side] * edge))
				clear = clear and point.y >= actor.global_position.y - 0.002
			if active & (1 << side):
				clear = clear and not walker._shoe_held[side]
			previous[side] = current
	_key(direction, false)
	_key(KEY_SHIFT, false)
	return clear and used == expect_pose and (not expect_pose or peak < MAX_STEP)

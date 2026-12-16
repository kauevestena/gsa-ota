extends "res://tests/drive_loop_smoke.gd"

const Walker = preload("res://street/walker.gd")


func _run() -> void:
	await _street()
	var walker: Walker = current_scene.get_node("Walker")
	_key(KEY_W, true)
	await _ticks(180)
	_key(KEY_W, false)
	if not await _wait_for_relax(walker):
		return
	var actor := walker._avatar
	var origin := walker.global_position
	var camera := root.get_camera_3d()
	var camera_pose := camera.global_transform
	var feet := [actor._ankles[0].global_position, actor._ankles[1].global_position]
	for tick in 26:
		await physics_frame
		var left := actor.to_local(actor.wheel_palm_position(0))
		var right := actor.wheel_palm_position(1)
		var elbow := actor._arm_rigs[0].get_bone_pose_rotation(1)
		actor.clear_surveyor_easy_arm()
		var relaxed := left.distance_to(actor.to_local(actor.wheel_palm_position(0)))
		if relaxed < 0.04 or relaxed > 0.12 or not actor.wheel_palm_position(1).is_equal_approx(right) or \
				left.x > -0.18 or left.y < 0.81 or left.y > 0.96 or left.z < -0.158:
			return _fail("One relaxed elbow moved too far or changed the other hand")
		actor.show_surveyor_easy_arm(walker._field_relax)
		actor.show_surveyor_easy_arm(walker._field_relax)
		if not actor._arm_rigs[0].get_bone_pose_rotation(1).is_equal_approx(elbow):
			return _fail("Reapplying a pose accumulated the left elbow")
		if not camera.global_transform.is_equal_approx(camera_pose) or not walker.global_position.is_equal_approx(origin):
			return _fail("The quiet pose moved the physical body or camera")
		for side in 2:
			if not actor._ankles[side].global_position.is_equal_approx(feet[side]):
				return _fail("The quiet pose touched a planted shoe")
	_key(KEY_D, true)
	await _ticks(20)
	_key(KEY_D, false)
	if walker._field_relax != 0.0 or actor._easy_arm_displayed or walker.global_position.distance_to(origin) < 0.10:
		return _fail("The quiet pose did not release into normal walking")
	await _street()
	walker = current_scene.get_node("Walker")
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	_key(KEY_A, true)
	_key(KEY_W, true)
	await _ticks(18)
	_key(KEY_A, false)
	_key(KEY_W, false)
	await _ticks(220)
	if not current_scene._can_enter_car() or walker._field_relax != 0.0 or walker._avatar._easy_arm_displayed:
		return _fail("The surveyor should keep both hands available near the door")
	_key(KEY_E, true)
	await _ticks(4)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car) or walker._avatar._easy_arm_displayed:
		return _fail("The surveyor did not board normally after waiting at the door")
	print("GSA_OTA_PLAYER_EASY_ARM_PASS")
	quit()


func _wait_for_relax(walker: Walker) -> bool:
	for tick in 330:
		await physics_frame
		if walker._field_relax >= 0.995:
			return true
	_fail("The normal open sidewalk did not offer a quiet left elbow")
	return false


func _street() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame

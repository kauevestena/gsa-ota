extends "res://tests/drive_loop_smoke.gd"
## Uses normal controls and the game's own look-back view.

var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock := "--baseline" in OS.get_cmdline_user_args()
var _max_hand_gap := 0.0
var _roof_gap := INF


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	var player_camera := root.get_camera_3d()
	_key(KEY_E, true)
	for frame in 4:
		await physics_frame
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Reverse check failed to board with E")
		return
	_key(KEY_R, true)
	for frame in 18:
		await physics_frame
	if _look(car) > 0.04:
		_fail("The look-back camera key alone must not turn the driver")
		return
	var args := OS.get_cmdline_user_args()
	var turn_key := KEY_A if "--left" in args else (KEY_D if "--right" in args else KEY_NONE)
	if turn_key != KEY_NONE:
		_key(turn_key, true)
	_key(KEY_S, true)
	var peak := 0.0
	var slowest := 0.0
	var reverse_for := 0
	var previous := _look(car)
	var worst_step := 0.0
	for frame in 51:
		await physics_frame
		var accepted := car.get_real_velocity().dot(-car.global_basis.z)
		if accepted < -0.50:
			reverse_for += 1
		slowest = minf(slowest, accepted)
		var yaw := _look(car)
		peak = maxf(peak, yaw)
		worst_step = maxf(worst_step, absf(yaw - previous))
		previous = yaw
		_seat_bounds(car)
		if frame == 39 and not _capture.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if img == null or img.is_empty() or img.save_png(_capture.path_join("reverse-driver.png")) != OK:
				_fail("Could not capture the normal look-back view")
				return
			print("Reverse pose camera: car %s camera %s" % [car.global_transform, player_camera.global_transform])
	_key(KEY_S, false)
	if turn_key != KEY_NONE:
		_key(turn_key, false)
	_key(KEY_SPACE, true)
	for frame in 41:
		await physics_frame
		_seat_bounds(car)
	_key(KEY_SPACE, false)
	_key(KEY_R, false)
	if reverse_for < 25 or slowest > -3.5 or player_camera != root.get_camera_3d():
		_fail("The reversing pose must be driven by actual rearward travel")
		return
	if not _stock and (peak < 0.79 or peak > 0.95 or _look(car) > 0.04 or worst_step > 0.057 or
			_max_hand_gap > 0.004 or _roof_gap < 0.003):
		_fail("Driver glance lost the wheel, head room, or smooth shoulder turn: yaw %.3f, hands %.4f, roof %.4f" %
			[peak, _max_hand_gap, _roof_gap])
		return
	print("Reverse pose: %.1f degree glance, %.2f mm palm gap, %.2f mm cab-roof gap; %.3f m/s actual reverse." %
		[rad_to_deg(peak), _max_hand_gap * 1000, _roof_gap * 1000, slowest])
	print("GSA_OTA_REVERSE_DRIVER_GLANCE_PASS")
	quit()


func _look(car: SurveyCar) -> float:
	var pose: Transform3D = car.global_transform.affine_inverse() * car._driver._head_pivot.global_transform
	var forward: Vector3 = -pose.basis.z
	return absf(atan2(-forward.x, -forward.z))


func _seat_bounds(car: SurveyCar) -> void:
	for side in 2:
		var grip := SurveyCar.WHEEL_LEFT if side == 0 else SurveyCar.WHEEL_RIGHT
		var gap: float = car._driver.wheel_palm_position(side).distance_to(car._wheel.to_global(grip))
		_max_hand_gap = maxf(_max_hand_gap, gap)
	var cap: Node3D = car._driver._head_pivot.get_node("Headwear")
	for part: MeshInstance3D in cap.find_children("*", "MeshInstance3D", true, false):
		for vertex in part.mesh.get_faces():
			_roof_gap = minf(_roof_gap, 0.6985 - car.to_local(part.to_global(vertex)).y)

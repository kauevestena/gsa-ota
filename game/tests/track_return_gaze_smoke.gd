extends "res://tests/track_arm_swing_smoke.gd"
## Observe the first change of support on the stock dead-end turnaround.
## The render path compares the ordinary camera with and without the look.

func _run() -> void:
	if DisplayServer.get_name() == "headless" and not _framing:
		return _fail("The turnaround comparison needs a renderer")
	# Two stock keyboard routes: the north end gives a profile close-up;
	# the south end holds the normal view farther back on the pavement.
	for farther: bool in [false, true]:
		var accepted := await _observe_return(farther)
		RenderingServer.render_loop_enabled = true
		if accepted and not _framing:
			accepted = await _finish_footstep_mix()
		unload_current_scene()
		for i in 4:
			await process_frame
		if not _framing:
			await RenderingServer.frame_post_draw
			await process_frame
		if not accepted:
			return _fail("The track resident must glance into both standard returns")
	print("GSA_OTA_TRACK_RETURN_GAZE_FRAME_PASS 2" if _framing else "GSA_OTA_TRACK_RETURN_GAZE_NATIVE_PASS 2")
	quit.call_deferred(0)


func _observe_return(farther: bool) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var resident = current_scene.get_node("Pedestrians").get_child(3)
	var model = resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	if model.outfit_id != "track jacket":
		return false
	RenderingServer.render_loop_enabled = false
	var tick := 0
	var eyes_led := false
	var keys: Array = [[KEY_D, 440], [KEY_W, 42], [0, 3220]] if farther \
		else [[KEY_D, 445], [KEY_W, 560], [KEY_A, 80], [KEY_S, 80], [0, 700]]
	var first_tick := 3620 if farther else 1530
	for leg: Array in keys:
		if leg[0] != 0:
			_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
			tick += 1
			if tick < first_tick or tick > first_tick + 80 or not walker.is_on_floor() or root.get_camera_3d() != camera:
				continue
			var active = resident._legs[resident._active_leg(resident._elapsed)]
			var phase: float = (resident._elapsed - active.starts_at - active.travel_time) / active.turn_time
			if active.corner_radius > 0.0 or absf(active.turn_angle) < deg_to_rad(165.0) \
					or resident._glance_time > 0.0 or resident._yield_mark >= 0:
				continue
			var yaw: float = model._head_pivot.rotation.y
			var eyes: float = resident._turn_eye_yaw
			if phase > 0.10 and phase < 0.15:
				eyes_led = eyes_led or (absf(eyes) > deg_to_rad(8.0) and absf(yaw) < deg_to_rad(5.0))
			if not eyes_led or phase < 0.315 or phase > 0.35 or absf(yaw) < 0.27:
				continue
			var depth: float = -(camera.global_transform.affine_inverse() * model.global_position).z
			var min_depth := 5.0 if farther else 2.0
			var max_depth := 6.0 if farther else 3.0
			if depth < min_depth or depth > max_depth or not _readable(walker, camera,
					model.to_global(Vector3.UP * 0.045), model.to_global(Vector3.UP * 1.72), depth):
				continue
			# Include the visible neck with the head. Do not forgive any
			# new rendered differences elsewhere in the frame.
			var crop := _head_area(model._head_pivot.global_position, camera)
			if not root.get_visible_rect().grow(-5.0).encloses(crop):
				continue
			if not _framing:
				var lower := _feet(model)
				var before_pose := walker.global_transform
				var before_camera := camera.global_transform
				var stock: float = resident._glance_yaw - model.applied_glance_chest
				var stock_eyes: float = resident._eye_yaw
				RenderingServer.render_loop_enabled = true
				paused = true
				model.look_sideways(stock, stock_eyes)
				var a := await _frame()
				model.look_sideways(yaw, stock_eyes + eyes)
				var b := await _frame()
				model.look_sideways(stock, stock_eyes)
				var aa := await _frame()
				model.look_sideways(yaw, stock_eyes + eyes)
				RenderingServer.render_loop_enabled = false
				paused = false
				var touched := _local_pixels(a, b, Rect2i(crop)) if not a.is_empty() and a.size() == b.size() else -1
				if a != aa or touched < 20 or lower != _feet(model) or before_pose != walker.global_transform 						or before_camera != camera.global_transform:
					printerr("Turn evidence differed outside the head or didn't change enough pixels: ", touched)
					return false
			print("GSA_OTA_TRACK_RETURN_GAZE_VIEW ", JSON.stringify([farther, tick, phase, depth, yaw, eyes]))
			return true
		if leg[0] != 0:
			_key(leg[0], false)
	return false


func _feet(model: Node3D) -> Array[Transform3D]:
	return [model._ankles[0].global_transform, model._ankles[1].global_transform]


func _head_area(pivot: Vector3, camera: Camera3D) -> Rect2:
	var crop := Rect2(camera.unproject_position(pivot), Vector2.ONE)
	for u in [-0.21, 0.21]:
		for v in [-0.17, 0.29]:
			for w in [-0.16, 0.16]:
				crop = crop.expand(camera.unproject_position(pivot + Vector3(u, v, w)))
	return crop.grow(5.0)

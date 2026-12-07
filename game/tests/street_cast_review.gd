extends SceneTree
## Record a natural pass from the production walking camera. Do not move the
## camera or resident, stage props, disable traffic, or inject an avatar pose.

var _capture_dir := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Street cast capture requires a graphical display")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	# Use the normal Street button rather than bypassing title readiness.
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var resident: Node3D = current_scene.get_node("Pedestrians").get_child(0)
	var model: Node3D = resident.get_node("StreetHuman")
	var camera: Camera3D = root.get_camera_3d()
	var origin := walker.global_position
	var resident_origin := resident.global_position

	# Jog east across the crossing, then north toward the Oficina pavement.
	# The stills are the evidence here. Simulate all intervening ticks, but
	# only draw when an ordinary-camera view is ready to be sampled.
	var was_rendering := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	_key(KEY_D, true)
	for i in 59:
		await physics_frame
	_key(KEY_D, false)
	if walker.global_position.x < origin.x + 4.0 or not walker.is_on_floor():
		RenderingServer.render_loop_enabled = was_rendering
		_fail("Missed natural sidewalk approach: did not cross on foot")
		return
	_key(KEY_W, true)
	var recorded := 0
	var previous := resident_origin
	for i in 300:
		await physics_frame
		if camera != root.get_camera_3d() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			break
		var feet := model.to_global(Vector3(0.0, 0.04, 0.0))
		var head := model.to_global(Vector3(0.0, 1.72, 0.0))
		var distance := (camera.global_transform.affine_inverse() * feet).z * -1.0
		var target := 9.0 if recorded == 0 else 6.0
		if absf(distance - target) > 0.22 or recorded > 1 or not walker.is_on_floor():
			continue
		if not _readable(walker, camera, feet, head, target):
			continue
		if resident.global_position.distance_to(previous) < 0.55:
			continue
		var label := "approach" if recorded == 0 else "near"
		print("GSA_OTA_CAST_VIEW %s %.2f m camera depth, %.1f pixels tall at 540p, %s" %
			[label, distance, _height(camera, feet, head), model.outfit_id])
		if not _capture_dir.is_empty():
			RenderingServer.render_loop_enabled = was_rendering
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or shot.is_empty() or shot.save_png(_capture_dir.path_join("street-cast-%s.png" % label)) != OK:
				_key(KEY_W, false)
				_fail("Could not capture the unaltered walking camera")
				return
			RenderingServer.render_loop_enabled = false
		previous = resident.global_position
		recorded += 1
		if recorded == 2:
			break
	_key(KEY_W, false)
	RenderingServer.render_loop_enabled = was_rendering
	var travel := walker.global_position - origin
	if recorded != 2 or travel.z > -9.0:
		_fail("Missed natural sidewalk approach: %d views, walker delta %s" % [recorded, str(travel)])
		return
	if not await _check_returning_resident(walker, resident, model, camera):
		_fail("Missed the work-jacket front from the same walking camera")
		return
	print("GSA_OTA_LIVE_CAST_REVIEW_PASS")
	quit()


func _check_returning_resident(walker: CharacterBody3D, resident: Node3D, model: Node3D, camera: Camera3D) -> bool:
	# Let the resident turn at the end of the same sidewalk and walk back.
	# Only skip unrecorded draws; routing, inputs, lighting and camera are live.
	var was_rendering := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	var found := false
	for tick in 2200:
		await physics_frame
		if camera != root.get_camera_3d() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			break
		var feet := model.to_global(Vector3(0.0, 0.04, 0.0))
		var head := model.to_global(Vector3(0.0, 1.72, 0.0))
		var depth := -(camera.global_transform.affine_inverse() * feet).z
		var face_to_camera := (-resident.global_basis.z).dot(feet.direction_to(camera.global_position))
		if face_to_camera < 0.70 or depth < 6.5 or depth > 8.5 or not _readable(walker, camera, feet, head, depth):
			continue
		print("GSA_OTA_CAST_VIEW return %.2f m camera depth, %.1f pixels tall at 540p, %.2f facing" %
			[depth, _height(camera, feet, head), face_to_camera])
		found = true
		break
	RenderingServer.render_loop_enabled = was_rendering
	if not found or _capture_dir.is_empty():
		return found
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	return shot != null and not shot.is_empty() and shot.save_png(_capture_dir.path_join("street-cast-return.png")) == OK


func _height(camera: Camera3D, feet: Vector3, head: Vector3) -> float:
	return absf(camera.unproject_position(feet).y - camera.unproject_position(head).y) * 540.0 / root.get_visible_rect().size.y


func _readable(walker: CharacterBody3D, camera: Camera3D, feet: Vector3, head: Vector3, depth: float) -> bool:
	if camera.is_position_behind(head) or _height(camera, feet, head) < (62.0 if depth > 7.0 else 93.0):
		return false
	var view := root.get_visible_rect()
	var avatar := walker.global_position - Vector3.UP * 0.15
	var avatar_x := camera.unproject_position(avatar).x
	for point in [feet, head]:
		var screen := camera.unproject_position(point)
		if not view.grow(-view.size.y * 0.07).has_point(screen) or absf(screen.x - avatar_x) < view.size.y * 0.11:
			return false
	for point in [feet.lerp(head, 0.24), feet.lerp(head, 0.81)]:
		var sight := PhysicsRayQueryParameters3D.create(camera.global_position, point)
		if not walker.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
			return false
	return true


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

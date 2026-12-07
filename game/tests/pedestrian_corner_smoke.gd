extends "res://tests/street_cast_review.gd"
## Take public controls around the south crossing, then watch a resident on
## Travessa Norte. Neither the NPC nor the production camera is repositioned.

const CORNER := Vector3(14.55, 0.06, -20.65)


func _run() -> void:
	if not _capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Corner capture requires a graphical display")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var resident: Node3D = current_scene.get_node("Pedestrians").get_child(3)
	var model: Node3D = resident.get_node("StreetHuman")
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	# Run all 1,044 keyboard ticks, but don't draw the unrecorded approach
	# on the software renderer. Resume normal drawing before camera review.
	var was_rendering := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	await _take_leg(KEY_D, 504)
	await _take_leg(KEY_W, 540)
	RenderingServer.render_loop_enabled = was_rendering
	if absf(walker.global_position.x - 17.8) > 0.4 or absf(walker.global_position.z + 17.5) > 0.4:
		_fail("Could not reach the north corner: %s" % walker.global_position)
		return
	var stage := 0
	var readable := 0
	var eyes_first := false
	var head_lead := 0.0
	var settle_yaw := INF
	for tick in 380:
		await physics_frame
		if camera != root.get_camera_3d() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			_fail("Corner check left the production walking camera")
			return
		var where := resident.global_position
		var heading := angle_difference(0.0, resident.rotation.y)
		var head_yaw: float = model._head_pivot.rotation.y
		var feet := model.to_global(Vector3(0, 0.04, 0))
		var head := model.to_global(Vector3(0, 1.72, 0))
		var depth := -(camera.global_transform.affine_inverse() * feet).z
		if not _readable(walker, camera, feet, head, depth):
			continue
		readable += 1
		if absf(heading) < 0.02 and where.z > CORNER.z:
			eyes_first = eyes_first or (model._eye_step <= -2 and absf(head_yaw) < deg_to_rad(6.0))
			head_lead = maxf(head_lead, head_yaw)
		var matches := false
		match stage:
			0:
				matches = where.z > CORNER.z + 0.09 and where.z < CORNER.z + 0.18 and absf(heading) < 0.03
			1:
				matches = where.distance_to(CORNER) < 0.005 and absf(heading - PI / 4.0) < 0.09
			2:
				matches = where.x < CORNER.x - 0.55 and absf(where.z - CORNER.z) < 0.005 and absf(heading - PI / 2.0) < 0.03
		if not matches:
			continue
		print("GSA_OTA_CORNER_VIEW %d: %.1f px at 540p, %.1f° at %s" %
			[stage, _height(camera, feet, head), rad_to_deg(heading), where])
		if not _capture_dir.is_empty():
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or shot.is_empty() or shot.save_png(_capture_dir.path_join("resident-corner-%d.png" % stage)) != OK:
				_fail("Could not save a corner view")
				return
		stage += 1
		if stage == 3:
			settle_yaw = absf(head_yaw)
			break
	if stage != 3 or readable < 45:
		_fail("Missed a readable approach, planted turn, or onwards walk: %d poses, %d frames" % [stage, readable])
		return
	if not eyes_first or head_lead < deg_to_rad(20.0) or settle_yaw > deg_to_rad(2.0):
		_fail("No eyes-first anticipation, insufficient head lead, or gaze held after the turn: %s, %.1f°, %.1f°" %
			[eyes_first, rad_to_deg(head_lead), rad_to_deg(settle_yaw)])
		return
	print("Eyes led the turn, head led the body %.1f°, and settled within %.1f°." %
		[rad_to_deg(head_lead), rad_to_deg(settle_yaw)])
	print("GSA_OTA_RESIDENT_CORNER_PASS")
	quit()


func _take_leg(key: Key, ticks: int) -> void:
	_key(key, true)
	for frame in ticks:
		await physics_frame
	_key(key, false)

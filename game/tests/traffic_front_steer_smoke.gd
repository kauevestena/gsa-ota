extends "res://tests/traffic_body_lean_smoke.gd"
## Exercise the two front-wheel pivots through real accepted road motion.

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car: Ambient = current_scene.get_node("TrafficWest")
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	walker.global_position = Vector3(-19.25, 0.90, -17.5)
	var camera := root.get_camera_3d()
	if not _stock and not _verify_spindle_tags(car):
		return
	var previous := car.global_position
	var angle := car.rotation.y
	var steer_max := 0.0
	var correct := 0
	var settled := 0
	var split := 0
	var logged := false
	for i in 380:
		await physics_frame
		var distance := previous.distance_to(car.global_position)
		var accepted := angle_difference(angle, car.rotation.y)
		previous = car.global_position
		angle = car.rotation.y
		var steer: Vector2 = car.get("_front_steer") if not _stock else Vector2.ZERO
		var active := maxf(absf(steer.x), absf(steer.y))
		steer_max = maxf(steer_max, active)
		if absf(accepted) > 0.006 and distance > 0.045 and steer.x * accepted > 0.0 and steer.y * accepted > 0.0 and active > 0.10:
			correct += 1
		if absf(accepted) < 0.0001 and active < 0.002:
			settled += 1
		if distance > 0.04 and accepted * (absf(steer.x) - absf(steer.y)) > 0.0000005:
			split += 1
		if i == 273 and _visible_side(car, camera, i):
			print("Traffic steer camera: car=%s camera=%s" % [car.global_transform, camera.global_transform])
			logged = true
			if not _capture.is_empty():
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				if img == null or img.is_empty() or img.save_png(_capture.path_join("traffic-hatchback-steering.png")) != OK:
					_fail("Could not capture ordinary corner camera")
					return
	print("Traffic steering: %.3f rad, %d matched frames, %d inside-wheel leads, %d settled frames." %
		[steer_max, correct, split, settled])
	if not logged or (not _stock and (steer_max < 0.15 or steer_max > 0.1701 or correct < 45 or split < 1 or settled < 30)):
		_fail("The fronts must steer into actual road curvature and settle on the straight")
		return
	print("GSA_OTA_TRAFFIC_FRONT_STEER_PASS")
	quit()


func _verify_spindle_tags(car: Ambient) -> bool:
	var body := car.get_node("TrafficHatchback") as MeshInstance3D
	var arrays := body.mesh.surface_get_arrays(0)
	var uv2 := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var pts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var left := 0
	var right := 0
	for i in range(0, idx.size(), 3):
		var side := uv2[idx[i]].y
		if absf(side) < 0.5:
			continue
		for corner in 3:
			var vertex := idx[i + corner]
			if uv2[vertex].y != side or uv2[vertex].x > 0.5 or pts[vertex].x * side < 0.73 or pts[vertex].z > -0.85:
				_fail("An axle steer tag reaches a side panel or rear wheel")
				return false
		if side < 0.0:
			left += 1
		else:
			right += 1
	const COMPACT_FRONT_WHEEL_TRIANGLES := 78 + 2 * 8
	if left != COMPACT_FRONT_WHEEL_TRIANGLES or right != COMPACT_FRONT_WHEEL_TRIANGLES or idx.size() / 3 != HATCH_SPRUNG_TRIANGLES + HATCH_FIXED_TRIANGLES:
		_fail("Front wheels must reuse their entire existing draw batch")
		return false
	print("Traffic front steer: %d and %d tagged tire triangles, current total %d." % [left, right, idx.size() / 3])
	return true

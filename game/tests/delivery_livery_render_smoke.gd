extends SceneTree
## Production traffic, sunlight, and walking camera. Only the walker's
## starting mark changes; the van is never moved by this test.

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("Livery check needs an actual renderer")
		return
	if not await _capture(Vector3(-13.8, 0.90, 29.8), true):
		return
	if not await _capture(Vector3(-15.8, 0.90, 29.8), false):
		return
	print("GSA_OTA_DELIVERY_LIVERY_RENDER_PASS 2")
	quit()


func _capture(mark: Vector3, shaded: bool) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var van := current_scene.get_node("TrafficDockVan") as CharacterBody3D
	var camera := root.get_camera_3d()
	walker.global_position = mark
	var toward_sun := Vector3.ZERO
	for light: DirectionalLight3D in current_scene.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			toward_sun = light.global_basis.z.normalized()
			break
	RenderingServer.render_loop_enabled = false
	for tick in 1500:
		await physics_frame
		var axis := van.global_basis.x
		var side := signf(axis.dot(van.global_position.direction_to(camera.global_position)))
		var center := van.to_global(Vector3(side * 0.69, 0.594, 0.91))
		var depth := -(camera.global_transform.affine_inverse() * center).z
		if depth < 5.0 or depth > 12.0 or (side * axis).dot(toward_sun) < 0.25:
			continue
		if (side * axis).dot(center.direction_to(camera.global_position)) < 0.60:
			continue
		var screen := camera.unproject_position(center)
		if not root.get_visible_rect().grow(-46.0).has_point(screen) or 				absf(screen.x - camera.unproject_position(walker.global_position).x) < 102.0:
			continue
		var world := van.get_world_3d().direct_space_state
		var clear := true
		for z: float in [0.55, 0.91, 1.27]:
			var target := van.to_global(Vector3(side * 0.69, 0.60, z))
			var eye := PhysicsRayQueryParameters3D.create(camera.global_position, target, 1,
				[walker.get_rid(), van.get_rid()])
			var sun := PhysicsRayQueryParameters3D.create(target, target + toward_sun * 70.0, 1,
				[van.get_rid()])
			if not world.intersect_ray(eye).is_empty() or 					shaded == world.intersect_ray(sun).is_empty():
				clear = false
				break
		if not clear:
			continue
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		var bitmap := root.get_texture().get_image()
		if bitmap == null or bitmap.is_empty():
			return _fail("The rendered livery frame was unavailable")
		var kind := "shade" if shaded else "sun"
		if not _output.is_empty() and bitmap.save_png(_output.path_join("traffic-delivery-livery-" + kind + ".png")) != OK:
			return _fail("Could not save livery capture in " + kind)
		var badge := van.to_global(Vector3(side * 0.675, 0.635, 0.91 - 1.84 * 0.26))
		var enamel := van.to_global(Vector3(side * 0.675, 0.58, 0.91 + 1.40 * 0.26))
		var b_uv := camera.unproject_position(badge)
		var e_uv := camera.unproject_position(enamel)
		var dark := _mean_luma(bitmap, b_uv)
		var bright := _mean_luma(bitmap, e_uv)
		print("Delivery livery %s: badge %.3f at %s, enamel %.3f at %s, depth %.2f m." % \
			[kind, dark, b_uv, bright, e_uv, depth])
		if dark < 0.0 or bright - dark < 0.14:
			return _fail("Expected a distinct ivory field and petrol badge in " + kind)
		return true
	return _fail("No ordinary traffic view found for " + ("shade" if shaded else "sun"))


func _mean_luma(image: Image, where: Vector2) -> float:
	if image == null or image.is_empty():
		return -1.0
	var p := Vector2i(where.round())
	if p.x < 1 or p.y < 1 or p.x >= image.get_width() - 1 or p.y >= image.get_height() - 1:
		return -1.0
	var total := 0.0
	for y in range(-1, 2):
		for x in range(-1, 2):
			total += image.get_pixel(p.x + x, p.y + y).get_luminance()
	return total / 9.0


func _fail(message: String) -> bool:
	RenderingServer.render_loop_enabled = true
	push_error(message)
	quit(1)
	return false

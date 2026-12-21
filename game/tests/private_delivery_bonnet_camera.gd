extends SceneTree
## Depot traffic selects its own positions. Use only the live walking camera.
const PLAYER_MARKS := [Vector3(17.8, 0.90, 22.0), Vector3(12, 0.90, 30.6),
	Vector3(6, 0.90, 30.6), Vector3(0, 0.90, 30.6), Vector3(-6, 0.90, 30.6),
	Vector3(-12, 0.90, 30.6), Vector3(12, 0.90, 32.0), Vector3(6, 0.90, 32.0),
	Vector3(0, 0.90, 32.0), Vector3(-6, 0.90, 32.0), Vector3(-12, 0.90, 32.0)]
var _output := OS.get_environment("GSA_PRIVATE_EVIDENCE_SHOTS")
var _seen: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	for mark: Vector3 in PLAYER_MARKS:
		if await _capture(mark) and _seen.size() == 2:
			print("GSA_OTA_PRIVATE_DELIVERY_BONNET_CAMERA_PASS 2")
			quit()
			return
	_fail("Could not find both naturally lit and shaded bonnet views")


func _capture(mark: Vector3) -> bool:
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
	var draw := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	for tick in 2100:
		await physics_frame
		var point := van.to_global(Vector3(0.0, 0.25, -1.60))
		var depth := -(camera.global_transform.affine_inverse() * point).z
		var to_camera := point.direction_to(camera.global_position)
		if depth < 4.7 or depth > 11.2 or to_camera.dot(-van.global_basis.z) < 0.47 or to_camera.y < 0.115:
			continue
		var center := camera.unproject_position(point)
		if not root.get_visible_rect().grow(-80.0).has_point(center) or absf(center.x - 480.0) < 74.0:
			continue
		var front := camera.unproject_position(van.to_global(Vector3(0.0, 0.178, -1.85)))
		var aft := camera.unproject_position(van.to_global(Vector3(0.0, 0.275, -1.33)))
		if absf(front.y - aft.y) < 4.0:
			continue
		var space := van.get_world_3d().direct_space_state
		var shade := 0
		var sight := true
		for x: float in [-0.44, 0.0, 0.44]:
			var at := van.to_global(Vector3(x, 0.27, -1.59))
			var ray := PhysicsRayQueryParameters3D.create(camera.global_position, at, 1,
				[walker.get_rid(), van.get_rid()])
			var sun := PhysicsRayQueryParameters3D.create(at, at + toward_sun * 70.0, 1, [van.get_rid()])
			if not space.intersect_ray(ray).is_empty():
				sight = false
				break
			if not space.intersect_ray(sun).is_empty():
				shade += 1
		if not sight or shade not in [0, 3]:
			continue
		var light := "sun" if shade == 0 else "shade"
		if _seen.has(light):
			continue
		print("GSA_OTA_PRIVATE_DELIVERY_BONNET_FRAME ", light, " ", [mark, tick, depth, center,
			front, aft, van.global_transform, camera.global_transform])
		if not _output.is_empty():
			if DisplayServer.get_name() == "headless":
				_fail("Expected a native renderer"); return false
			paused = true
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			paused = false
			var image := root.get_texture().get_image()
			if image == null or image.get_size() != Vector2i(960, 540) or image.save_png(_output.path_join(light + ".png")) != OK:
				_fail("Could not save the bonnet view"); return false
		_seen[light] = true
		RenderingServer.render_loop_enabled = draw
		return true
	RenderingServer.render_loop_enabled = draw
	return false


func _fail(message: String) -> void:
	RenderingServer.render_loop_enabled = true
	push_error(message)
	quit(1)

extends SceneTree
## Evidence-only: normal camera on the parked estate and a staged street-sun witness.
var _frames := OS.get_environment("GSA_PRIVATE_ESTATE_WHEEL_FRAMES")
var _selected: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var street := current_scene
	var walker := street.get_node("Walker") as CharacterBody3D
	var wagon := street.get_node("DepotParkedWagon") as StaticBody3D
	var camera := root.get_camera_3d()
	var sun_direction := Vector3.ZERO
	for light: DirectionalLight3D in street.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			sun_direction = light.global_basis.z.normalized()
			break
	var native := DisplayServer.get_name() != "headless"
	RenderingServer.render_loop_enabled = false
	# The real parking spot supplies shade. The same static resource at a
	# second pavement on the ordinary map supplies the sun comparison.
	var original_mark := wagon.global_position
	for stage: Vector3 in [original_mark, Vector3(-23.5,0.67,20.0), Vector3(22.1,0.67,14.0), Vector3(21.2,0.67,26.0), Vector3(-22.0,0.67,-20.0), Vector3(22.1,0.67,-24.0), Vector3(-21.0,0.67,30.4), Vector3(20.0,0.67,30.5)]:
		wagon.global_position = stage
		var offset := stage - original_mark
		for placement: Vector3 in [Vector3(19.7,0.90,-5.1), Vector3(13.32,0.90,-4.8),
				Vector3(20.8,0.90,-3.8), Vector3(12.5,0.90,-3.6),
				Vector3(19.4,0.90,-6.1), Vector3(13.42,0.90,-6.1)]:
			placement += offset
			walker.global_position = placement
			for frame in 66:
				await physics_frame
			var side := signf(wagon.to_local(camera.global_position).x)
			var space := wagon.get_world_3d().direct_space_state
			for axle: float in [-1.2,1.2]:
				var hub := wagon.to_global(Vector3(.955 * side,-.30,axle))
				var depth := -(camera.global_transform.affine_inverse() * hub).z
				var where := camera.unproject_position(hub)
				var edge := camera.unproject_position(hub + Vector3.UP * .17)
				if depth < 4.0 or depth > 11.0 or where.distance_to(edge) < 8.0 					or not root.get_visible_rect().grow(-85.0).has_point(where) 					or absf(where.x - 480.0) < 65.0:
					continue
				var sight := PhysicsRayQueryParameters3D.create(camera.global_position, hub, 1,
					[walker.get_rid(), wagon.get_rid()])
				if not space.intersect_ray(sight).is_empty():
					continue
				var sun := PhysicsRayQueryParameters3D.create(hub, hub + sun_direction * 70.0, 1, [wagon.get_rid()])
				var light := "sun" if space.intersect_ray(sun).is_empty() else "shade"
				var key := "%s-%s" % [light, "rear" if axle > 0.0 else "front"]
				if _selected.has(key) or (offset != Vector3.ZERO and light != "sun"):
					continue
				_selected[key] = true
				print("GSA_PRIVATE_ESTATE_WHEEL_FRAME ", key, " ", [placement, depth, where, edge, wagon.global_transform, camera.global_transform])
				if native:
					paused = true
					RenderingServer.render_loop_enabled = true
					await RenderingServer.frame_post_draw
					paused = false
					var photo := root.get_texture().get_image()
					if _frames.is_empty() or photo == null or photo.get_size() != Vector2i(960, 540) 						or photo.save_png(_frames.path_join(key + ".png")) != OK:
						push_error("Failed to retain normal gameplay image")
						quit(1)
						return
					RenderingServer.render_loop_enabled = false
		if _selected.size() == 4:
			break
	RenderingServer.render_loop_enabled = true
	print("GSA_PRIVATE_ESTATE_WHEEL_CANDIDATE_VIEWS ", _selected.keys())
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for frame in 18:
		await physics_frame
	quit(0 if _selected.has("shade-front") and _selected.has("sun-front") else 1)

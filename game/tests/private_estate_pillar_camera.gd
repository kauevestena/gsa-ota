extends SceneTree
## Evidence only: unmodified gameplay camera and original street lighting.
var _output := OS.get_environment("GSA_PRIVATE_ESTATE_PILLAR_PICS")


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
	var direction := Vector3.ZERO
	for light: DirectionalLight3D in street.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			direction = light.global_basis.z.normalized()
			break
	var native := DisplayServer.get_name() != "headless"
	for row: Array in [["shade", wagon.global_position, Vector3(19.7, 0.90, -5.1)],
			["sun",Vector3(-23.5, 0.67, 20),Vector3(-26.8, 0.90, 22.4)]]:
		# The ordinary car supplies shade; stage the exact same car on
		# unobstructed pavement only for the complementary sun witness.
		var tag: String = row[0]
		wagon.global_position = row[1]
		walker.global_position = row[2]
		for frame in 66:
			await physics_frame
		var center := wagon.to_global(Vector3(0, 0.370, -0.973))
		var depth := -(camera.global_transform.affine_inverse() * center).z
		var pixel := camera.unproject_position(center)
		if depth < 4.2 or depth > 9.0 or not root.get_visible_rect().grow(-85).has_point(pixel):
			_fail("Not an ordinary readable cowl view")
			return
		var space := wagon.get_world_3d().direct_space_state
		var lights := []
		for x: float in [-0.38,-0.12,0.15,0.34]:
			var at := wagon.to_global(Vector3(x,0.370,-0.973))
			var sight := PhysicsRayQueryParameters3D.create(camera.global_position,at,1,[walker.get_rid(),wagon.get_rid()])
			if not space.intersect_ray(sight).is_empty():
				_fail("View of the cowl is blocked")
				return
			var sun := PhysicsRayQueryParameters3D.create(at,at + direction * 70,1,[wagon.get_rid()])
			lights.append(space.intersect_ray(sun).is_empty())
		print("GSA_OTA_PRIVATE_ESTATE_PILLAR_FRAME ", tag, " ", [depth,pixel,lights,wagon.global_transform,camera.global_transform])
		if (tag == "shade" and lights.has(true)) or (tag == "sun" and lights.has(false)):
			_fail("Expected uniform cowl sunlight or shade")
			return
		if native:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image == null or image.get_size() != Vector2i(960, 540) or _output.is_empty() \
					or image.save_png(_output.path_join(tag + ".png")) != OK:
				_fail("Could not retain a normal-size street image")
				return
		var from := walker.global_position
		_key(KEY_SHIFT, true)
		_key(KEY_D if tag == "sun" else KEY_A, true)
		for motion_frame in 30:
			await physics_frame
			if motion_frame not in [4, 9, 14, 19, 24, 29]:
				continue
			var depth_motion := -(camera.global_transform.affine_inverse() * center).z
			var track := camera.unproject_position(center)
			if depth_motion < 3.5 or depth_motion > 9.0 or not root.get_visible_rect().grow(-40).has_point(track):
				_fail("Walking camera lost the wagon")
				return
			print("GSA_OTA_PRIVATE_ESTATE_PILLAR_FRAME ", tag, "_motion_", motion_frame, " ",
				[depth_motion, track, walker.global_transform, camera.global_transform])
			if native:
				await RenderingServer.frame_post_draw
				var moving_image := root.get_texture().get_image()
				if moving_image.get_size() != Vector2i(960, 540) \
						or moving_image.save_png(_output.path_join("%s-motion-%02d.png" % [tag, motion_frame])) != OK:
					_fail("Could not retain a walking view")
					return
		_key(KEY_D if tag == "sun" else KEY_A, false)
		_key(KEY_SHIFT, false)
		if walker.global_position.distance_to(from) < 0.10:
			_fail("No player movement during comparison")
			return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for frame in 18:
		await physics_frame
	print("GSA_OTA_PRIVATE_ESTATE_PILLAR_CAMERA_PASS 14")
	quit()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

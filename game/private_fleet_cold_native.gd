extends SceneTree
## Numeric-only diagnostic: ordinary title input and first Street frame.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file("res://Title.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var title := current_scene
	var button: Button = title.get_node("Center/Content/Street")
	if not button.has_focus():
		quit(2)
		return
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = down
		Input.parse_input_event(key)
	await scene_changed
	var ready := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var draw := Time.get_ticks_usec()
	var street := current_scene
	var camera := root.get_camera_3d()
	var actor: Node3D = street.get_node("Walker")
	var image := root.get_texture().get_image()
	if street.get_child_count() != 64 or not street.has_node("TrafficWest") or camera == null \
			or image == null or image.get_size() != Vector2i(960, 540):
		quit(3)
		return
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(image.get_data())
	print("GSA_PRIVATE_COLD_FLEET_NATIVE ", JSON.stringify([ready - start, draw - start,
		hash.finish().hex_encode(), str(actor.global_transform), str(camera.global_transform),
		ResourceLoader.has_cached("res://street/street_vehicle_builder.gd")]))
	unload_current_scene()
	for i in 4:
		await process_frame
	quit()

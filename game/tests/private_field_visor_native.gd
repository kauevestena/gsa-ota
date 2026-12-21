extends SceneTree
## Capture the actual Street camera, not an enlarged character-review camera.
var _shots := OS.get_environment("GSA_PRIVATE_EVIDENCE_SHOTS")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	for lighting in ["sun", "low-light"]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var walker := current_scene.get_node("Walker") as CharacterBody3D
		var camera := current_scene.get_node("Camera") as Camera3D
		if lighting == "low-light":
			for light in current_scene.get_children():
				if light is DirectionalLight3D and light.shadow_enabled:
					light.light_energy = 0.22
		await _ticks(30)
		var start := walker.global_position
		_key(KEY_SHIFT, true)
		_key(KEY_S, true)
		await _ticks(38)
		if walker.global_position.distance_to(start) < 0.60:
			_fail("The walking witness never moved"); return
		for tick in [38, 45, 52]:
			if tick != 38:
				await _ticks(7)
			if not await _sample(lighting + "-forward-%d" % tick, walker, camera):
				return
		_key(KEY_S, false)
		_key(KEY_D, true)
		for tick in [12, 24, 36]:
			await _ticks(12)
			if not await _sample(lighting + "-side-%d" % tick, walker, camera):
				return
		_key(KEY_D, false)
		_key(KEY_SHIFT, false)
	print("GSA_OTA_PRIVATE_FIELD_VISOR_CAMERA_PASS 12")
	quit()


func _sample(label: String, walker: CharacterBody3D, camera: Camera3D) -> bool:
	var model: Node3D = walker._avatar
	var head: Node3D = model._head_pivot
	var visor := head.to_global(Vector3(0.0, 0.133, -0.13))
	var on_screen := camera.unproject_position(visor)
	if not root.get_visible_rect().has_point(on_screen) or visor.distance_to(camera.global_position) < 3.0:
		_fail("The field cap is not visible at ordinary gameplay distance"); return false
	print("GSA_OTA_PRIVATE_FIELD_VISOR_FRAME ", label, " ", [walker.global_position,
		model.global_transform, head.global_transform, camera.global_transform, on_screen])
	if _shots.is_empty():
		return true
	if DisplayServer.get_name() == "headless":
		_fail("Frame comparison requires a native display"); return false
	paused = true
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	paused = false
	if image == null or image.is_empty() or image.get_size() != Vector2i(960, 540) \
			or image.save_png(_shots.path_join(label + ".png")) != OK:
		_fail("Could not preserve " + label); return false
	return true


func _ticks(frames: int) -> void:
	for tick in frames:
		await physics_frame


func _key(code: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)

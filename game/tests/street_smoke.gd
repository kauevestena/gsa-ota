extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var initial := walker.position
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	for frame in range(60):
		await physics_frame
	event.pressed = false
	Input.parse_input_event(event)
	if walker.position.z > initial.z - 3.0 or not walker.is_on_floor():
		push_error("Walker failed to traverse the road")
		quit(1)
		return
	if get_root().get_camera_3d().position.distance_to(walker.position) > 5.0:
		push_error("Street camera lost the walker")
		quit(1)
		return
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	Input.parse_input_event(cancel)
	Input.flush_buffered_events()
	await scene_changed
	if current_scene.scene_file_path != "res://Title.tscn":
		push_error("Escape did not return to title")
		quit(1)
		return
	print("GSA_OTA_STREET_WALKED")
	quit()

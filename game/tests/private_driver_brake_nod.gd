extends SceneTree
## Evidence-only: ordinary Street entry, board, accelerate and brake.
const Wait = preload("res://tests/boarding_wait.gd")
var _output := OS.get_environment("GSA_PRIVATE_DRIVER_BRAKE_PICTURES")
var _trace := HashingContext.new()
var _motion: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	await process_frame
	var title := current_scene
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	for attempt in 45:
		if current_scene != null and current_scene != title:
			break
		await process_frame
	if current_scene == null or not current_scene.scene_file_path.ends_with("/street/street.tscn"):
		_fail("Title did not enter the Street")
		return
	await _wait_frames(25)
	_key(KEY_E,true)
	await _wait_frames(2)
	_key(KEY_E,false)
	var car := current_scene.get_node("SurveyCar") as CharacterBody3D
	if not await Wait.until_seated(self, car):
		_fail("The normal E route did not seat the driver")
		return
	var actor := car.get_node("SeatedSurveyor")
	_trace.start(HashingContext.HASH_SHA256)
	await _wait_frames(12)
	var neutral: float = actor._head_pivot.rotation.x
	_key(KEY_W,true)
	for i in 80:
		await physics_frame
		_sample(car,actor)
	_key(KEY_W,false)
	var approach: float = car.get_real_velocity().dot(-car.global_basis.z)
	if approach < 4.0:
		_fail("The car did not reach rolling speed before braking")
		return
	var alternate := OS.get_environment("GSA_PRIVATE_DRIVER_RENDER_VIEW") == "reverse-camera"
	if alternate:
		_key(KEY_R,true)
	_key(KEY_SPACE,true)
	for i in 43:
		await physics_frame
		_sample(car,actor)
		if i in [4,12,20] and not _output.is_empty():
			if not await _image("brake-%02d" % i):
				return
	_key(KEY_SPACE,false)
	if alternate:
		_key(KEY_R,false)
	for i in 30:
		await physics_frame
		_sample(car,actor)
	if absf(car.get_real_velocity().dot(-car.global_basis.z)) > 0.03 or absf(actor._head_pivot.rotation.x - neutral) > 0.001:
		_fail("Braking or release did not settle at the original pose")
		return
	var largest := 0.0
	for pitch in _motion:
		largest = maxf(largest,absf(pitch-neutral))
	print("GSA_OTA_PRIVATE_DRIVER_BRAKE_TRACE ", _trace.finish().hex_encode(), " ", _motion.size())
	print("GSA_OTA_PRIVATE_DRIVER_BRAKE_HEAD ", JSON.stringify({"approach":approach,"peak_degrees":rad_to_deg(largest),"ending_degrees":rad_to_deg(actor._head_pivot.rotation.x-neutral)}))
	var street := current_scene
	_key(KEY_ESCAPE,true)
	await process_frame
	_key(KEY_ESCAPE,false)
	for attempt in 45:
		if current_scene != null and current_scene != street:
			break
		await process_frame
	if current_scene == null or current_scene.scene_file_path != "res://Title.tscn":
		_fail("Escape did not restore the ordinary Title")
		return
	await _wait_frames(90)
	print("GSA_OTA_PRIVATE_DRIVER_BRAKE_ROUTE_PASS")
	quit()


func _sample(car: CharacterBody3D, actor: Node3D) -> void:
	_motion.append(actor._head_pivot.rotation.x)
	var row := [
		car.global_transform,car.get_real_velocity(),root.get_camera_3d().global_transform,
		car._wheel.global_transform,actor._body.transform,actor._leg_rig.transform]
	for side in 2:
		row.append_array([actor._shoulders[side].transform,actor._hips[side].transform,
			actor._knees[side].transform,actor._ankles[side].transform,actor._arm_rigs[side].get_bone_pose(1)])
	_trace.update(var_to_bytes(row))


func _image(id: String) -> bool:
	# One ordinary screenshot per chosen brake phase. Do not step the
	# world during capture or move the actual chase camera.
	paused = true
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	paused = false
	if picture == null or picture.get_size() != Vector2i(960,540) or picture.save_png(_output.path_join(id + ".png")) != OK:
		_fail("Could not capture the normal camera")
		return false
	return true


func _wait_frames(ticks: int) -> void:
	for i in ticks:
		await physics_frame


func _key(code: Key, held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = held
	Input.parse_input_event(event)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)

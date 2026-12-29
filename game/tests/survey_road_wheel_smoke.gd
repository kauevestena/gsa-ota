extends SceneTree
## Observe real wheel travel through ordinary street and chase cameras.

const BoardingWait = preload("res://tests/boarding_wait.gd")
const SurveyCar = preload("res://street/survey_car.gd")

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _baseline := "--baseline" in OS.get_cmdline_user_args()
var _car: SurveyCar
var _wheels: Array[MeshInstance3D] = []
var _worst_error := 0.0
var _positive_toe := 0.0
var _negative_toe := 0.0
var _was_rendering := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Road-wheel screenshots require a renderer")
		return
	_was_rendering = RenderingServer.render_loop_enabled
	if not _output.is_empty():
		RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	_car = current_scene.get_node("SurveyCar") as SurveyCar
	if not _baseline and not _verify_art():
		return
	_key(KEY_W, true)
	_key(KEY_A, true)
	await _wait(18)
	_key(KEY_W, false)
	_key(KEY_A, false)
	await _wait(18)
	if not await _capture("walk"):
		return
	_key(KEY_E, true)
	await _wait(2)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, _car):
		_fail("E did not board the ordinary parked survey car")
		return
	await _wait(28)
	if not await _capture("parked"):
		return
	_key(KEY_W, true)
	if not await _check_travel(30, 0.52):
		return
	_key(KEY_D, true)
	if not await _check_travel(26, 1.50) or not await _capture("turn"):
		return
	_key(KEY_D, false)
	_key(KEY_W, false)
	_key(KEY_SPACE, true)
	if not await _check_travel(32, 0.85):
		return
	if not await _check_travel(12, 0.0, true):
		return
	_key(KEY_SPACE, false)
	_key(KEY_R, true)
	_key(KEY_S, true)
	if not await _check_travel(27, -0.50) or not await _capture("reverse"):
		return
	_key(KEY_R, false)
	_key(KEY_A, true)
	if not await _check_travel(25, -1.0):
		return
	_key(KEY_A, false)
	_key(KEY_S, false)
	_key(KEY_SPACE, true)
	if not await _check_travel(34, -0.60):
		return
	_key(KEY_SPACE, false)
	_key(KEY_E, true)
	await _wait(2)
	_key(KEY_E, false)
	var exited := false
	for tick in 240:
		await physics_frame
		if not _car.occupied and current_scene.get_node("Walker").is_physics_processing():
			exited = true
			break
	if not exited:
		_fail("Could not walk beside the survey car after parking")
		return
	await _wait(23)
	if not await _capture("side"):
		return
	if not _baseline:
		if _positive_toe < 0.05 or _negative_toe < 0.05:
			_fail("Both actual turn directions should show the tighter inner front wheel")
			return
		print("Road wheel steering: %.1f° and %.1f° maximum inner/outer angle difference." %
			[rad_to_deg(_positive_toe), rad_to_deg(_negative_toe)])
		print("GSA_OTA_FRONT_WHEEL_STEER_PASS")
	# Return to the same car. Check a measured obstacle only after all
	# ordinary walking and chase camera captures.
	if not _baseline:
		_key(KEY_E, true)
		await _wait(2)
		_key(KEY_E, false)
		if not await BoardingWait.until_seated(self, _car):
			_fail("Could not reboard for the low-speed stop check")
			return
		_add_stop()
		_key(KEY_S, true)
		if not await _check_travel(18, -0.002) or not await _check_travel(12, 0.0, true):
			return
		_key(KEY_S, false)
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	await process_frame
	RenderingServer.render_loop_enabled = _was_rendering
	print("GSA_OTA_SURVEY_ROAD_WHEELS_BASELINE_CAPTURED" if _baseline else "GSA_OTA_SURVEY_ROAD_WHEELS_PASS")
	quit()


func _verify_art() -> bool:
	var needs_srgb := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	for path in ["SurveyReceiverHousing", "LeftClothSeatback", "RightClothSeatback",
			"SurveyWheelFenders", "LeftFrontDoor/DoorMirror", "RightFrontDoor/DoorMirror"]:
		var panel := _car.get_node_or_null(path) as MeshInstance3D
		var paint := panel.material_override as StandardMaterial3D if panel != null else null
		if paint == null or not paint.vertex_color_use_as_albedo or paint.vertex_color_is_srgb != needs_srgb:
			return _fail("Survey detail must reuse the existing Compatibility paint shader: " + path)
	var stock := CylinderMesh.new()
	stock.radial_segments = 10
	var per_wheel := stock.get_faces().size() / 3
	for side in ["Left", "Right"]:
		for axle in ["Front", "Rear"]:
			var wheel := _car.get_node_or_null(side + axle + "RoadWheel") as MeshInstance3D
			var pos := Vector3(-0.82 if side == "Left" else 0.82, -0.28,
				-1.2 if axle == "Front" else 1.2)
			if wheel == null or not wheel.position.is_equal_approx(pos):
				return _fail("Both original axle center positions are required")
			if wheel.mesh.get_surface_count() != 1 or wheel.mesh.get_faces().size() / 3 > per_wheel:
				return _fail("A replacement wheel must fit its original mesh budget")
			if not wheel.mesh.get_aabb().size.is_equal_approx(Vector3(0.24, 0.68, 0.68)):
				return _fail("Wheel width and diameter must fit the unchanged silhouette")
			if not _wheels.is_empty() and (wheel.mesh != _wheels[0].mesh or
					wheel.material_override != _wheels[0].material_override):
				return _fail("Share a single wheel mesh and opaque rim atlas")
			var finish := wheel.material_override as StandardMaterial3D
			if (finish == null or finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or
					finish.albedo_texture == null or not finish.albedo_texture.get_image().has_mipmaps()):
				return _fail("The original rim and sidewall need one opaque mipmapped atlas")
			if not finish.vertex_color_use_as_albedo or finish.vertex_color_is_srgb:
				return _fail("Keep the original survey wheel paint shader variant")
			_wheels.append(wheel)
	var cover := (_wheels[0].material_override as StandardMaterial3D).albedo_texture.get_image()
	# Read the four stud centers and adjoining recesses from the original
	# atlas dimensions. They belong inside the existing steel dish.
	for radius_y in [-1, 1]:
		for radius_x in [-1, 1]:
			var stud := cover.get_pixel(64 + radius_x * 9 - int(radius_x < 0), 64 + radius_y * 9 - int(radius_y < 0))
			var recess := cover.get_pixel(64 + radius_x * 11 - int(radius_x < 0), 64 + radius_y * 11 - int(radius_y < 0))
			if stud.get_luminance() < recess.get_luminance() + 0.12 or stud.get_luminance() > 0.78:
				return _fail("The matte hub needs four distinct stud faces inside the pressed steel")
	print("GSA_OTA_SURVEY_PRESSED_HUB_PASS")
	var colliders := _car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)):
		return _fail("Wheel art changed the original physics envelope")
	print("Survey road wheels: %d/%d triangles per wheel, 4 draw surfaces, original axles and collider." %
		[_wheels[0].mesh.get_faces().size() / 3, per_wheel])
	return true


func _check_travel(ticks: int, required: float, held := false) -> bool:
	var moved := 0.0
	var start_phase := 0.0 if _baseline else atan2(_wheels[1].basis.y.z, _wheels[1].basis.y.y)
	for tick in ticks:
		var position := _car.global_position
		await physics_frame
		var travel := (_car.global_position - position).dot(-_car.global_basis.z)
		moved += travel
		if not _baseline:
			var desired := start_phase - moved / 0.34
			var left_angle := _steer_angle(_wheels[0])
			var right_angle := _steer_angle(_wheels[2])
			if left_angle > 0.24 and right_angle > 0.24:
				_positive_toe = maxf(_positive_toe, left_angle - right_angle)
			elif left_angle < -0.24 and right_angle < -0.24:
				_negative_toe = maxf(_negative_toe, left_angle - right_angle)
			for wheel in _wheels:
				var steering := _steer_angle(wheel)
				if absf(wheel.basis.x.y) > 0.00001 or absf(steering) > 0.40 or wheel.position.z > 0.0 and absf(steering) > 0.00001:
					return _fail("Only the front axles can yaw; wheels must not tilt")
				var straight := Basis(Vector3.UP, -steering) * wheel.basis
				var measured := atan2(straight.y.z, straight.y.y)
				var error := absf(angle_difference(measured, desired))
				_worst_error = maxf(_worst_error, error)
				if error > 0.0001:
					return _fail("Road wheels must roll with accepted ground motion at the unchanged radius")
	if (held and absf(moved) > 0.001) or (required < 0.0 and moved > required) or (required > 0.0 and moved < required):
		return _fail("The test did not reach the expected signed travel: %.6f vs %.6f m" % [moved, required])
	print("Survey wheels: %d t, %+.6f m, max phase error %.7f rad." % [ticks, moved, _worst_error])
	return true


func _steer_angle(wheel: MeshInstance3D) -> float:
	var outward := wheel.basis.x * signf(wheel.position.x)
	return atan2(-outward.z, outward.x)


func _add_stop() -> void:
	var block := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.1, 1.2, 0.18)
	collision.shape = box
	block.add_child(collision)
	current_scene.add_child(block)
	block.global_transform = _car.global_transform.translated_local(Vector3(0, 0, 2.05))


func _capture(label: String) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return _fail("The test must keep the ordinary street camera")
	if not _output.is_empty():
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		RenderingServer.render_loop_enabled = false
		if shot == null or shot.is_empty() or shot.save_png(_output.path_join("survey-wheels-%s.png" % label)) != OK:
			return _fail("Could not preserve ordinary camera frame")
	print("%s car %s camera %s" % [label, _car.global_transform, camera.global_transform])
	return true


func _wait(frames: int) -> void:
	for tick in frames:
		await physics_frame


func _key(code: Key, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fail(reason: String) -> bool:
	RenderingServer.render_loop_enabled = _was_rendering
	push_error(reason)
	quit(1)
	return false

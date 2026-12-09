extends SceneTree
## Actual title, E boarding, normal chase camera and brake/reverse input.

const BoardingWait = preload("res://tests/boarding_wait.gd")
const SurveyCar = preload("res://street/survey_car.gd")

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock_control := "--baseline" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Survey rear art screenshot requires a renderer")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if not _stock_control and not _verify_mesh(car):
		return
	if not _stock_control and not _verify_quarter_shoulder(car):
		return
	var lamps := car.get_node("LeftBrakeLens").material_override as StandardMaterial3D
	var reversing := car.get_node("LeftReverseLens").material_override as StandardMaterial3D
	if lamps != car.get_node("RightBrakeLens").material_override or \
			reversing != car.get_node("RightReverseLens").material_override:
		_fail("The new lens shape broke left/right lighting parity")
		return
	_key(KEY_E, true)
	await _wait(2)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not enter the production survey car")
		return
	await _wait(35)
	if lamps.emission_enabled or reversing.emission_enabled or not await _capture("parked"):
		_fail("Could not review the unlit rear in the production chase camera")
		return
	_key(KEY_SPACE, true)
	await _wait(4)
	if not lamps.emission_enabled or reversing.emission_enabled or not await _capture("braking"):
		_fail("Brake input did not highlight only the painted red rear lenses")
		return
	_key(KEY_SPACE, false)
	_key(KEY_S, true)
	await _wait(16)
	if car.speed >= -0.8 or lamps.emission_enabled or not reversing.emission_enabled or \
			not await _capture("reverse"):
		_fail("Reverse input did not highlight only the reverse lenses")
		return
	_key(KEY_S, false)
	print("GSA_OTA_SURVEY_REAR_ART_PASS")
	quit()


func _verify_mesh(car: SurveyCar) -> bool:
	var trim := car.get_node_or_null("SurveyRearFascia") as MeshInstance3D
	if trim == null or trim.mesh.get_surface_count() != 1:
		return _fail("Batch the survey rear deck and bumper styling into one surface")
	if not _verify_rear_plate(trim):
		return false
	var box := trim.mesh.get_aabb()
	if box.position.z < 1.36 or box.end.z > 1.99 or box.size.x > 1.76 or box.end.y > 0.30:
		return _fail("Rear styling extends past the original exterior clearance")
	var triangles := trim.mesh.get_faces().size() / 3
	for label in ["LeftBrakeLens", "RightBrakeLens", "LeftReverseLens", "RightReverseLens"]:
		var lamp := car.get_node_or_null(label) as MeshInstance3D
		if lamp == null:
			return _fail("Missing independent lens surface: " + label)
		triangles += lamp.mesh.get_faces().size() / 3
	if triangles > 72:
		return _fail("Rear styling exceeded the stock lamp/plate/bumper triangle budget")
	var colliders := car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)):
		return _fail("Vehicle physics envelope was changed by art")
	print("Survey rear: %d/72 triangles, four independent lenses, stock collider." % triangles)
	return true


func _verify_rear_plate(trim: MeshInstance3D) -> bool:
	var finish := trim.material_override as StandardMaterial3D
	if finish == null or finish.albedo_texture == null or finish.next_pass != null:
		return _fail("Use one existing opaque rear surface for the printed plate")
	var atlas := finish.albedo_texture.get_image()
	if atlas.get_size() != Vector2i(64, 16) or not atlas.has_mipmaps() or finish.texture_repeat:
		return _fail("Bound the plate to its own small nonrepeating textured region")
	var data := trim.mesh.surface_get_arrays(0)
	var pts := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var tex := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var idx := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var plate_triangles := 0
	for i in range(0, idx.size(), 3):
		var plate_vertices := 0
		for j in 3:
			var point := pts[idx[i + j]]
			var uv := tex[idx[i + j]]
			if uv.is_equal_approx(Vector2(0.0625, 0.125)):
				continue
			if uv.x < 0.41 or uv.x > 0.94 or uv.y < 0.27 or uv.y > 0.73 or \
					absf(point.x) > 0.149 or point.y < -0.042 or point.y > 0.032 or point.z < 1.946 or point.z > 1.950:
				return _fail("Keep registration ink on the original plate faces")
			plate_vertices += 1
		if plate_vertices == 3:
			plate_triangles += 1
		elif plate_vertices != 0:
			return _fail("Each opaque face must sample only its assigned tile")
	var ink := 0
	for y in range(6, 11):
		for x in range(32, 55):
			if atlas.get_pixel(x, y).get_luminance() < 0.45:
				ink += 1
	if plate_triangles != 4 or ink < 35 or atlas.get_pixel(4, 2) != Color.WHITE:
		return _fail("The four original plate triangles need distinct printed marks and neutral surrounding paint")
	return true


func _verify_quarter_shoulder(car: SurveyCar) -> bool:
	var body := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return _fail("The pressed survey quarters must stay on the original opaque shell")
	var box := body.mesh.get_aabb()
	var same_start := box.position.is_equal_approx(Vector3(-0.88, -0.28, -1.91))
	var same_size := box.size.is_equal_approx(Vector3(1.76, 1.0825, 3.82))
	if not same_start or not same_size:
		return _fail("The rolled rear quarter changed the original survey shell envelope")
	var blend := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = blend[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = blend[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = blend[Mesh.ARRAY_INDEX]
	if indices.size() > 380 * 3:
		return _fail("The shoulder pressing exceeds its opaque shell triangle budget")
	for side: float in [-1.0, 1.0]:
		var mid := Vector3(side * 0.85426, 0.198, 1.804413)
		var rolled := false
		for i in points.size():
			var mixed_normal := side * normals[i].x > 0.40 and normals[i].z > 0.16
			if points[i].distance_squared_to(mid) < 0.00000001 and mixed_normal:
				rolled = true
				break
		if not rolled:
			return _fail("The fixed rear quarter needs a broad rolled surface turning into the back panel")
		var held_edges := PackedVector3Array([
			Vector3(side * 0.88, 0.08, 1.91), Vector3(side * 0.81, 0.28, 1.81),
			Vector3(side * 0.88, 0.08, SurveyCar.DOOR_LATCH_Z),
			Vector3(side * 0.81, 0.28, SurveyCar.DOOR_LATCH_Z)])
		for edge in held_edges:
			var found := false
			for point in points:
				if point.distance_squared_to(edge) < 0.00000001:
					found = true
					break
			if not found:
				return _fail("The new fixed quarter moved a retained body or door edge")
	print("Survey rear quarters: 159 mm turn-in, %d opaque shell triangles; latch and deck edges held." %
		[int(indices.size() / 3)])
	print("GSA_OTA_SURVEY_REAR_QUARTER_SHOULDER_PASS")
	return true


func _capture(label: String) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return false
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(_output.path_join("survey-rear-%s.png" % label)) != OK:
			return false
	print("Survey chase %s at %s" % [label, camera.global_position])
	return true


func _wait(frames: int) -> void:
	for tick in frames:
		await physics_frame


func _key(keycode: int, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = keycode
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false

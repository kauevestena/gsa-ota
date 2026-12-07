extends SceneTree
## The production R look-back camera after normal title and E boarding.

const BoardingWait = preload("res://tests/boarding_wait.gd")
const SurveyCar = preload("res://street/survey_car.gd")

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock_control := "--baseline" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Survey front art screenshot requires a renderer")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if not _stock_control and not _verify_mesh(car):
		return
	_key(KEY_E, true)
	await _wait(2)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not enter the production survey car")
		return
	await _wait(35)
	_key(KEY_R, true)
	await _wait(8)
	if not await _capture(car, "parked"):
		return
	_key(KEY_S, true)
	await _wait(20)
	if car.speed >= -0.8 or not await _capture(car, "reversing"):
		_fail("Could not review the moving front with actual reverse input and R held")
		return
	_key(KEY_R, false)
	_key(KEY_S, false)
	print("GSA_OTA_SURVEY_FRONT_ART_PASS")
	quit()


func _verify_mesh(car: SurveyCar) -> bool:
	var trim := car.get_node_or_null("SurveyFrontFascia") as MeshInstance3D
	if trim == null or trim.mesh.get_surface_count() != 1:
		return _fail("Batch the survey-front lights, grille, and bumper into one opaque surface")
	var paint := trim.material_override as StandardMaterial3D
	if paint == null or not paint.vertex_color_use_as_albedo or paint.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _fail("The complete front fascia must use one opaque vertex-painted finish")
	var bounds := trim.mesh.get_aabb()
	if bounds.position.z < -1.991 or bounds.end.z > -1.60 or bounds.size.x > 1.76 or \
			bounds.position.y < -0.166 or bounds.end.y > 0.285:
		return _fail("Front styling extends past the original exterior clearance")
	var triangles := trim.mesh.get_faces().size() / 3
	if triangles > 48:
		return _fail("Front styling exceeded the stock four-box triangle budget")
	var colliders := car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)) or \
			not colliders[0].transform.is_equal_approx(Transform3D.IDENTITY):
		return _fail("Vehicle physics envelope was changed by art")
	print("Survey front: %d/48 triangles; single surface, stock collider." % triangles)
	return true


func _capture(car: SurveyCar, label: String) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera") or car.to_local(camera.global_position).z > -3.0:
		return _fail("The production R camera does not face the front fascia")
	var left := car.to_global(Vector3(-0.84, 0.15, -1.94))
	var right := car.to_global(Vector3(0.84, -0.16, -1.99))
	var a := camera.unproject_position(left)
	var b := camera.unproject_position(right)
	if camera.is_position_behind(left) or camera.is_position_behind(right) or not root.get_visible_rect().grow(-8).has_point(a) or \
			not root.get_visible_rect().grow(-8).has_point(b) or absf(a.x - b.x) < root.size.x * 0.11:
		return _fail("Front styling is not fully readable in the ordinary viewport")
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(_output.path_join("survey-front-%s.png" % label)) != OK:
			return _fail("Could not save an ordinary R camera frame")
	print("Survey front %s car %s camera %s corners %s %s" %
		[label, car.global_transform, camera.global_transform, a, b])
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

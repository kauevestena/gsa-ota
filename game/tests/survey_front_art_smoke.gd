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
	if not _stock_control and (not _verify_mesh(car) or not _verify_bonnet(car) or \
			not _verify_glass_gradient(car) or not _verify_dash_finish(car)):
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


func _verify_dash_finish(car: SurveyCar) -> bool:
	var body := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return _fail("The cabin finish must stay on the original opaque shell")
	var arrays := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var sizes := SurveyCar.DASH_SIZE * 0.5
	var low := SurveyCar.DASH_CENTER - sizes
	var high := SurveyCar.DASH_CENTER + sizes
	var faces := Vector3i.ZERO
	for i in points.size():
		var at := points[i]
		if not is_equal_approx(absf(at.x), sizes.x):
			continue
		var inward := is_equal_approx(at.z, high.z)
		var windshield := is_equal_approx(at.z, low.z)
		var cap := is_equal_approx(at.y, high.y)
		var foot := is_equal_approx(at.y, low.y)
		var shade := tones[i].to_html(false)
		if norm[i].z > 0.995 and inward and (cap or foot):
			if shade != ("4b4f43" if cap else "716f5e"):
				return _fail("Dashboard fascia lost the muted lower insert")
			faces.x += 1
		elif norm[i].y > 0.995 and cap and (inward or windshield):
			if shade != ("51584d" if inward else "34423d"):
				return _fail("Dashboard crash pad lost its original broad slope of tone")
			faces.y += 1
		elif norm[i].z < -0.995 and windshield and at.y >= low.y - 0.00001 and at.y <= high.y + 0.00001:
			if shade != "333a36":
				return _fail("Interior paint spilled onto the retained windshield-side dash caster")
			faces.z += 1
	var split := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if faces != Vector3i(4, 4, 6 if split else 4):
		return _fail("The original cabin and windshield-side dash faces were changed")
	print("GSA_OTA_SURVEY_DASH_FINISH_PASS")
	return true


func _verify_glass_gradient(car: SurveyCar) -> bool:
	var shared: StandardMaterial3D
	var floor_alpha := INF
	var crown_alpha := 0.0
	for i in 8:
		var pane := car.find_child("CabinPane%d" % i, true, false) as MeshInstance3D
		if pane == null or pane.mesh.get_surface_count() != 1 or pane.mesh.get_faces().size() != (54 if i == 2 else 6):
			return _fail("Survey glazing added a surface or lost its articulated pane")
		var glass := pane.material_override as StandardMaterial3D
		if glass == null or (shared != null and glass != shared) or not glass.vertex_color_use_as_albedo or \
				glass.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
			return _fail("Survey glazing must share one transparent vertex-tinted finish")
		shared = glass
		var arrays := pane.mesh.surface_get_arrays(0)
		var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		if colors.size() != positions.size():
			return _fail("Survey glazing lost its baked glass tint")
		var bottom := 0
		var top := 0
		for j in positions.size():
			if positions[j].y < positions[bottom].y:
				bottom = j
			if positions[j].y > positions[top].y:
				top = j
		var low := colors[bottom].a * glass.albedo_color.a
		var high := colors[top].a * glass.albedo_color.a
		if low < 0.19 or high > 0.44 or high - low < 0.16 or \
				colors[top].get_luminance() - colors[bottom].get_luminance() < 0.16:
			return _fail("The brighter roof tint must leave the lower cabin and driver readable")
		floor_alpha = minf(floor_alpha, low)
		crown_alpha = maxf(crown_alpha, high)
	print("Survey glass gradient: eight single-surface panes; %.3f lower / %.3f upper opacity." %
		[floor_alpha, crown_alpha])
	print("GSA_OTA_SURVEY_GLASS_GRADIENT_PASS")
	return true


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
	if triangles != 46 or not _verify_grille_rails(trim.mesh):
		return _fail("Two folded grille rails must sit in the original opaque nose")
	var colliders := car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)) or \
			not colliders[0].transform.is_equal_approx(Transform3D.IDENTITY):
		return _fail("Vehicle physics envelope was changed by art")
	print("Survey front: %d/48 triangles; single surface, stock collider." % triangles)
	return true


func _verify_grille_rails(surface: Mesh) -> bool:
	var faces := surface.get_faces()
	var rail_faces := [0, 0]
	var outermost := [INF, INF]
	for i in range(0, faces.size(), 3):
		for rail in 2:
			var bottom := 0.038 if rail == 0 else 0.093
			var top := 0.067 if rail == 0 else 0.122
			var in_rail := true
			for j in 3:
				var v := faces[i + j]
				in_rail = in_rail and absf(absf(v.x) - 0.361) < 0.00001 and \
					v.y >= bottom - 0.00001 and v.y <= top + 0.00001
			if in_rail:
				rail_faces[rail] += 1
				for j in 3:
					outermost[rail] = minf(outermost[rail], faces[i + j].z)
	if rail_faces != [4, 4] or absf(outermost[0] + 1.933) > 0.00001 or \
			absf(outermost[1] + 1.917) > 0.00001:
		return false
	print("GSA_OTA_SURVEY_GRILLE_RAILS_PASS")
	return true


func _verify_bonnet(car: SurveyCar) -> bool:
	var surface := car.get_node_or_null("SurveyFrontBonnet") as MeshInstance3D
	if surface == null or surface.mesh.get_surface_count() != 1:
		return _fail("The sculpted bonnet must replace the stock slab with one surface")
	var finish := surface.material_override as StandardMaterial3D
	if finish == null or not finish.vertex_color_use_as_albedo or \
			finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _fail("The hood should use one opaque paint finish")
	var bounds := surface.mesh.get_aabb()
	if not is_equal_approx(bounds.position.x, -0.81) or not is_equal_approx(bounds.end.x, 0.81) or \
			not is_equal_approx(bounds.position.z, -1.81) or not is_equal_approx(bounds.end.z, -1.08) or \
			not is_equal_approx(bounds.end.y, 0.28) or bounds.position.y < 0.262:
		return _fail("The bonnet changed its outside profile")
	var faces := surface.mesh.get_faces()
	if faces.size() != 288:
		return _fail("Expected a bounded 96-triangle bonnet")
	for point in faces:
		if (is_equal_approx(absf(point.x), 0.81) or is_equal_approx(point.z, -1.81) or \
				is_equal_approx(point.z, -1.08)) and not is_equal_approx(point.y, 0.28):
			return _fail("The bonnet must still meet the surrounding car panels")
	var middle := _bonnet_height(faces, Vector3(0.015, 0.35, -1.48))
	for side: float in [-1.0, 1.0]:
		var line := _bonnet_height(faces, Vector3(side * 0.720, 0.35, -1.48))
		if not is_finite(line) or not is_finite(middle) or middle - line < 0.010:
			return _fail("The stamped line must be recessed geometry, not only painted")
	print("GSA_OTA_SURVEY_BONNET_PASS")
	return true


func _bonnet_height(triangles: PackedVector3Array, origin: Vector3) -> float:
	for i in range(0, triangles.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN,
			triangles[i], triangles[i + 1], triangles[i + 2])
		if hit is Vector3:
			return hit.y
	return INF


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

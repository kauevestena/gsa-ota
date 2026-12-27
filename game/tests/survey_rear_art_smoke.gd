extends SceneTree
## Actual title, E boarding, normal chase camera and brake/reverse input.

const BoardingWait = preload("res://tests/boarding_wait.gd")
const SurveyCar = preload("res://street/survey_car.gd")
const SurveyLamps = preload("res://tests/survey_lamp_contract.gd")

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock_control := "--baseline" in OS.get_cmdline_user_args()
var _compare_filter := "--compare-filter" in OS.get_cmdline_user_args()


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
	if not _stock_control and not _verify_hard_case_lid(car):
		return
	if not _stock_control and not _verify_hatch_glass(car):
		return
	if not _center_stop_matches(car, 0.0):
		_fail("The center lens must be inside the rear glass, on the shared unlit brake finish")
		return
	if not SurveyLamps.pair_matches(car, "Brake", 0.0) or not SurveyLamps.pair_matches(car, "Reverse", 0.0):
		_fail("Both rear lamp pairs must start unlit on the existing fleet program")
		return
	_key(KEY_E, true)
	await _wait(2)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not enter the production survey car")
		return
	await _wait(35)
	if not SurveyLamps.pair_matches(car, "Brake", 0.0) or not SurveyLamps.pair_matches(car, "Reverse", 0.0) or not await _capture("parked"):
		_fail("Could not review the unlit rear in the production chase camera")
		return
	_key(KEY_SPACE, true)
	await _wait(4)
	if not _center_stop_matches(car, 1.35) or not SurveyLamps.pair_matches(car, "Brake", 1.35) or not SurveyLamps.pair_matches(car, "Reverse", 0.0) or not await _capture("braking"):
		_fail("Brake input did not highlight only the painted red rear lenses")
		return
	_key(KEY_SPACE, false)
	_key(KEY_S, true)
	await _wait(16)
	if car.speed >= -0.8 or not _center_stop_matches(car, 0.0) or not SurveyLamps.pair_matches(car, "Brake", 0.0) or not SurveyLamps.pair_matches(car, "Reverse", 1.12) or \
			not await _capture("reverse"):
		_fail("Reverse input did not highlight only the reverse lenses")
		return
	_key(KEY_S, false)
	await _wait(60)
	if not is_zero_approx(car.speed) or not SurveyLamps.pair_matches(car, "Reverse", 0.0):
		_fail("The reverse lenses stayed lit after coasting to a stop")
		return
	if not _stock_control:
		print("GSA_OTA_SURVEY_CENTER_STOP_LENS_PASS")
		print("GSA_OTA_SURVEY_RED_LENS_PIGMENT_PASS 2")
	print("GSA_OTA_SURVEY_REAR_ART_PASS")
	if _compare_filter:
		var retiring := current_scene.get_instance_id()
		_key(KEY_ESCAPE, true)
		var exit_deadline := Time.get_ticks_msec() + 5000
		while (is_instance_id_valid(retiring) or current_scene == null or current_scene.scene_file_path != "res://Title.tscn") and Time.get_ticks_msec() < exit_deadline:
			await process_frame
		_key(KEY_ESCAPE, false)
		if current_scene == null or current_scene.scene_file_path != "res://Title.tscn":
			_fail("The rear sampler comparison must return to Title normally")
			return
		await RenderingServer.frame_post_draw
		var deadline := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < deadline:
			await process_frame
		if is_instance_id_valid(retiring):
			_fail("The survey Street did not retire")
			return
		print("GSA_OTA_REAR_SINGLE_LEVEL_NORMAL_EXIT_PASS")
	quit()



func _verify_hatch_glass(car: SurveyCar) -> bool:
	var pane := car.get_node_or_null("CabinPane2") as MeshInstance3D
	var front := car.get_node_or_null("CabinPane0") as MeshInstance3D
	if pane == null or front == null or pane.mesh.get_surface_count() != 1 \
			or pane.material_override != front.material_override \
			or pane.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return _fail("Heater lines must stay in the single original transparent glass pass")
	var bounds := pane.mesh.get_aabb()
	if not bounds.position.is_equal_approx(Vector3(-0.76, 0.278, 1.12)) \
			or not bounds.end.is_equal_approx(Vector3(0.76, 0.726, 1.36)):
		return _fail("Heater lines changed the original cabin envelope")
	var data := pane.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	if vertices.size() != 54 or colors.size() != 54:
		return _fail("Expected four traces, nine strips and no extra surface")
	var trace_total := 0
	for i in vertices.size():
		var point := vertices[i]
		var t := inverse_lerp(0.278, 0.726, point.y)
		if not is_equal_approx(point.z, lerpf(1.36, 1.12, t)) \
				or not is_equal_approx(absf(point.x), lerpf(0.76, 0.62, t)) \
				or absf(colors[i].a - lerpf(0.43, 0.82, t)) > 0.005:
			return _fail("Heater lines must stay planar without changing glass opacity")
		if colors[i].r > lerpf(0.30, 0.65, t) + 0.02:
			trace_total += 1
	if trace_total != 24:
		return _fail("Expected four six-vertex warm color traces")
	print("GSA_OTA_SURVEY_HATCH_GLASS_TRACE_PASS")
	return true


func _center_stop_matches(car: SurveyCar, energy: float) -> bool:
	if _stock_control:
		return true
	var lens := car.get_node_or_null("CenterStopLens") as MeshInstance3D
	if lens == null or lens.mesh.get_surface_count() != 1 or lens.mesh.get_faces().size() != 30:
		return false
	if lens.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or lens.material_override != SurveyLamps.Art.opaque_finish():
		return false
	var bounds := lens.mesh.get_aabb()
	if bounds.position.x < -0.154 or bounds.end.x > 0.154 or bounds.position.y < 0.659 or bounds.end.y > 0.701:
		return false
	for point in lens.mesh.get_faces():
		var glass := lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, point.y))
		if point.z - glass < 0.0099 or point.z - glass > 0.0141:
			return false
	var level: Variant = lens.get_instance_shader_parameter(&"survey_lens_energy")
	return level is float and is_equal_approx(level, energy)


func _verify_mesh(car: SurveyCar) -> bool:
	var trim := car.get_node_or_null("SurveyRearFascia") as MeshInstance3D
	if trim == null or trim.mesh.get_surface_count() != 1:
		return _fail("Batch the survey rear deck and bumper styling into one surface")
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
	var surface := trim.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var colors := surface[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := surface[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var paint := trim.material_override as StandardMaterial3D
	if paint == null or paint.albedo_texture == null or uv.size() != points.size():
		return _fail("The hatch garnish must stay in the existing opaque material")
	var mask := paint.albedo_texture.get_image()
	if mask == null or mask.has_mipmaps() or paint.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		return _fail("Keep the single-level garnish in the shared linear finish family")
	if mask.get_pixel(4, 2) != Color.WHITE \
			or mask.get_pixel(64, 29).r >= 0.80 or mask.get_pixel(10, 29) != Color.WHITE:
		return _fail("Keep the charcoal hatch garnish inside a plain surround")

	# The flared lower pressing has a satin front edge but never
	# reaches the separate lamps or the upper painted steel.
	var top := mask.get_pixel(64, 12).r
	var lower := mask.get_pixel(64, 40).r
	var lip := mask.get_pixel(33, 40).r
	if mask.get_pixel(40, 11) != Color.WHITE or mask.get_pixel(32, 40) != Color.WHITE \
			or mask.get_pixel(64, 57) != Color.WHITE or top < lower + 0.20 \
			or lip < lower + 0.06 or lower >= 0.65:
		return _fail("Expected the rounded garnish lip to fall into the deeper satin lower pressing")
	print("GSA_OTA_SURVEY_REAR_GARNISH_LIP_PASS")

	var panel_faces := 0
	var body_green := Color(car.body_paint).lightened(0.15).to_html(false)
	var lower_steel := Color(body_green).darkened(0.44)
	var upper_steel := Color(body_green).darkened(0.19)
	for i in range(0, indices.size(), 3):
		var on_panel := true
		for corner in 3:
			var point := points[indices[i + corner]]
			var at_side := absf(absf(point.x) - 0.789) < 0.00001
			var low := absf(point.y + 0.057) < 0.00001 and absf(point.z - 1.932) < 0.00001
			var high := absf(point.y - 0.148) < 0.00001 and absf(point.z - 1.902) < 0.00001
			on_panel = on_panel and at_side and (low or high)
		if not on_panel:
			for corner in 3:
				if not uv[indices[i + corner]].is_equal_approx(SurveyCar.TAIL_PAINT_PLAIN):
					return _fail("Apply the garnish only to the two hatch steel triangles")
			continue
		for corner in 3:
			var index := indices[i + corner]
			var expected_uv := Vector2(0.0 if points[index].x < 0.0 else 1.0,
				1.0 if points[index].y < 0.0 else 0.0)
			if not uv[index].is_equal_approx(expected_uv):
				return _fail("The hatch garnish UVs must cover the original steel rectangle")
			var expected := lower_steel if points[index].y < 0.0 else upper_steel
			# ArrayMesh stores the surface's vertex colors as truncated UNORM8.
			var expected_rgb := Vector3i(floori(expected.r * 255.0), floori(expected.g * 255.0), floori(expected.b * 255.0))
			var actual := colors[index]
			var actual_rgb := Vector3i(roundi(actual.r * 255.0), roundi(actual.g * 255.0), roundi(actual.b * 255.0))
			if actual_rgb != expected_rgb or not is_equal_approx(actual.a, 1.0):
				return _fail("Rear steel should shade from the deck to the bumper within the original opaque panel")
		panel_faces += 1
	if panel_faces != 2:
		return _fail("Keep the original two rear panel triangles")
	print("GSA_OTA_SURVEY_REAR_STEEL_PASS")
	print("GSA_OTA_SURVEY_TAIL_GARNISH_PASS")
	var grip := 0
	var bevel := 0
	for i in range(0, indices.size(), 3):
		var inside := true
		var crest := false
		for corner in 3:
			var p := points[indices[i + corner]]
			inside = inside and absf(p.x) <= 0.183 and p.y >= 0.072 and p.y <= 0.134 and p.z >= 1.906 and p.z <= 1.935
			crest = crest or absf(p.z - 1.907) < 0.00001
		if inside:
			grip += 1
			bevel += int(crest)
	if grip != 12 or bevel != 6:
		return _fail("Tailgate pull must have 6 grip triangles and 6 rounded upper returns above the plate")
	var colliders := car.find_children("*", "CollisionShape3D", false, false)
	if colliders.size() != 1 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)):
		return _fail("Vehicle physics envelope was changed by art")
	print("GSA_OTA_SURVEY_TAILGATE_PULL_PASS")
	print("Survey rear: %d/72 triangles, four independent lenses, stock collider." % triangles)
	return true


func _verify_hard_case_lid(car: SurveyCar) -> bool:
	var body := car.get_node("SurveyBodyShell") as MeshInstance3D
	var arrays := body.mesh.surface_get_arrays(0)
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var faces := 0
	for start in range(0, indices.size(), 3):
		var on_lid := true
		for corner in 3:
			var p := points[indices[start + corner]]
			on_lid = on_lid and absf(p.y - 0.482) < 0.00001 and absf(p.x + 0.315) <= 0.209 and absf(p.z - 0.943) <= 0.184
		if not on_lid:
			continue
		var center := 0
		for corner in 3:
			var at := indices[start + corner]
			var p := points[at]
			var middle := Vector2(p.x + 0.315, p.z - 0.943).length_squared() < 0.00000001
			if normals[at].y < 0.9999 or colors[at].to_html(false) != ("485754" if middle else "84918a"):
				return _fail("Hard-case finish must stay on its original upward lid")
			center += int(middle)
		if center != 1:
			return _fail("The molded lid must reuse its original fan")
		faces += 1
	if faces != 8:
		return _fail("The larger case needs exactly eight unmodified lid triangles")
	print("GSA_OTA_SURVEY_HARD_CASE_LID_PASS")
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
	# Guard the old body budget separately from the twelve tightly scoped
	# front wiper triangles. Only the two authored low-glass strips qualify.
	var wipers := 0
	var blade_sides := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var windscreen_detail := true
		var center_x := 0.0
		for corner in 3:
			var point := points[indices[i + corner]]
			var front := lerpf(-1.08, -0.62, inverse_lerp(0.278, 0.726, point.y))
			var proud := front - point.z
			windscreen_detail = windscreen_detail and point.y > 0.281 and point.y < 0.398 \
				and absf(point.x) < 0.682 and (absf(proud - 0.008) < 0.00002 or absf(proud - 0.012) < 0.00002)
			center_x += point.x / 3.0
		if windscreen_detail:
			wipers += 1
			if center_x < 0.07:
				blade_sides.x += 1
			else:
				blade_sides.y += 1
	if wipers != 12 or blade_sides != Vector2i(6, 6):
		return _fail("Keep two bounded six-triangle front wipers on the original shell")
	var retainers := 0
	for i in range(0,indices.size(),3):
		if _is_cargo_tie_down(points[indices[i]],points[indices[i+1]],points[indices[i+2]]):
			retainers += 1
	if retainers != 20:
		return _fail("The two cargo straps must contain exactly twenty bounded triangles")
	if indices.size() - (wipers + retainers) * 3 > 380 * 3:
		return _fail("The original opaque shell, excluding only bounded additions, exceeds its triangle budget")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		var proxy := (body.mesh as ArrayMesh).shadow_mesh
		if proxy == null or proxy.get_faces().size() != indices.size() - wipers * 3 - 6:
			return _fail("Keep the original shell shadow without casting the decorative wipers")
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


# Two narrow webbing strips conform to the original large case only.
static func _is_cargo_tie_down(a: Vector3,b: Vector3,c: Vector3) -> bool:
	var direction := signf(a.x + 0.315)
	for v: Vector3 in [a,b,c]:
		var p := v - Vector3(-0.315,0.303,0.943)
		if absf(p.x - direction * 0.108) > 0.01701 or p.y < 0.00199 or p.y > 0.18101 or absf(p.z)>0.20701:
			return false
	return true


func _capture(label: String) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return false
	if _compare_filter:
		if DisplayServer.get_name() == "headless" or not _compare_single_level_filter(label):
			return false
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(_output.path_join("survey-rear-%s.png" % label)) != OK:
			return false
	print("Survey chase %s at %s" % [label, camera.global_position])
	return true


func _compare_single_level_filter(label: String) -> bool:
	var trim := current_scene.get_node("SurveyCar/SurveyRearFascia") as MeshInstance3D
	var live := trim.material_override as StandardMaterial3D
	var previous := live.duplicate() as StandardMaterial3D
	previous.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	if previous.albedo_texture != live.albedo_texture:
		return _fail("Texture unexpectedly diverged between sampler variants")
	var images: Array[PackedByteArray] = []
	for material: StandardMaterial3D in [previous, live, previous]:
		trim.material_override = material
		RenderingServer.force_draw(true, 0.0)
		var image := root.get_texture().get_image()
		if image == null or image.get_size() != Vector2i(960,540):
			trim.material_override = live
			return _fail("Missing rear shader comparison image")
		images.append(image.get_data())
	trim.material_override = live
	if images[0].is_empty() or images[0] != images[1] or images[0] != images[2]:
		return _fail("Rear single-level sampler changed pixels: " + label)
	print("GSA_OTA_REAR_SINGLE_LEVEL_FILTER_EXACT ",label)
	return true


func _wait(frames: int) -> void:
	for tick in frames:
		await physics_frame


func _key(keycode: int, pressed: bool) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = pressed
	Input.parse_input_event(key)
	Input.flush_buffered_events()


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false

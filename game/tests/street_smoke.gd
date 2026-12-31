extends SceneTree

const BoardingWait = preload("res://tests/boarding_wait.gd")

const FaceProbe = preload("res://street/face_skin_probe.gd")
const Pedestrian = preload("res://street/pedestrian.gd")
const Walker = preload("res://street/walker.gd")
const Street = preload("res://street/street.gd")
const WardrobeGrain = preload("res://street/street_wardrobe.gd")
const StreetHuman = preload("res://street/street_human.gd")
const SurveyCar = preload("res://street/survey_car.gd")
const SurveyLamps = preload("res://tests/survey_lamp_contract.gd")
const SatchelCheck = preload("res://tests/street_satchel_check.gd")

var _capture_dir := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _sample_drive_draws := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	if FaceProbe._bank_checked or FaceProbe._index_cache.size() != 1 			or FaceProbe._index_bytes <= 0 or FaceProbe._index_bytes > 64 * 1024:
		push_error("The stock cast constructed a full-face index instead of only the stubble patch")
		quit(1)
		return
	print("GSA_OTA_STOCK_FACE_PROBE_LAZY_PASS")
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	var pedestrian: Node3D = current_scene.get_node("Pedestrians").get_child(0)
	var starting_walk := pedestrian.position
	var traffic: CharacterBody3D = current_scene.get_node("TrafficEast")
	var traffic_start := traffic.position
	if not _verify_batched_street_winding() or not _verify_first_frontage_indexing() \
			or not _verify_torso_grain_strip():
		quit(1)
		return
	if not _verify_survey_receiver(car) or not _verify_roof_crossbar_finish(car) or not _verify_roof_skin(car) or not _verify_door_mirrors(car) or \
			not _verify_seatbacks(car) or not _verify_wheel_fenders(car) or not _verify_equipment_tray(car) or not _verify_hatch_wiper(car) or \
			not await _capture("on-foot"):
		quit(1)
		return
	if not _verify_character_sky_bounce() or not await _verify_street_humans(walker):
		quit(1)
		return
	if not SatchelCheck.verify(current_scene.get_node("Pedestrians").get_child(1)):
		quit(1)
		return
	if not _verify_pedestrian_turn(pedestrian) or not _verify_oficina_clearance(pedestrian) or \
			not _verify_corner_clearance(current_scene.get_node("Pedestrians").get_child(3)) or \
			not _verify_corner_progress(current_scene.get_node("Pedestrians").get_child(3)):
		quit(1)
		return
	if not _verify_resident_stature() or not _verify_foot_contacts() or not _verify_swing_boundaries() or \
		not _verify_resident_cadence() or not _verify_resident_head_balance() or not _verify_ramp_footfalls() or \
		not _verify_planted_endpoint_turns() or not _verify_turn_balance() or not _verify_work_jacket_return_gaze() \
		or not _verify_quilted_turn_gaze():
		quit(1)
		return
	if not await _verify_pedestrian_glance(pedestrian, walker):
		quit(1)
		return
	if not await _verify_grounded_rest(walker):
		quit(1)
		return
	if _capture_dir.is_empty() and not await _verify_surveyor_jog(walker):
		quit(1)
		return
	if not await _cannot_enter_through_wall(walker, car):
		quit(1)
		return
	# Only this still-capture smoke pauses between requested images. The
	# keyboard events, simulation ticks, checks and video recordings are unchanged.
	_sample_drive_draws = not _capture_dir.is_empty() and DisplayServer.get_name() != "headless" and \
			"--continuous-smoke-render" not in OS.get_cmdline_user_args()
	if _sample_drive_draws:
		RenderingServer.render_loop_enabled = false
	var drove := await _drive(walker, car)
	if _sample_drive_draws:
		RenderingServer.render_loop_enabled = true
		_sample_drive_draws = false
	if not drove:
		quit(1)
		return
	if absf(pedestrian.position.z - starting_walk.z) < 1.0 or not is_equal_approx(pedestrian.position.x, starting_walk.x):
		push_error("Sidewalk pedestrian did not follow the route")
		quit(1)
		return
	if traffic.position.distance_to(traffic_start) < 8.0:
		push_error("Ambient traffic did not advance around the block")
		quit(1)
		return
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
	# Isolate the extra avatar's cache effects from the existing rendered
	# fixtures, which have all been captured before this numerical check.
	var cast := current_scene.get_node("Pedestrians")
	if not _verify_resident_endpoint_footfalls(cast.get_child(1), "COMMUTER") or \
			not _verify_resident_endpoint_footfalls(cast.get_child(3), "TRACK_RESIDENT") or \
			not _verify_resident_endpoint_footfalls(cast.get_child(0), "WORK_COAT") or \
			not _verify_resident_endpoint_footfalls(cast.get_child(4), "QUILTED_VEST"):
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
	print("GSA_OTA_STREET_DROVE")
	quit()



func _verify_resident_endpoint_footfalls(resident: Pedestrian, marker: String) -> bool:
	var probe := StreetHuman.new()
	probe.variant = resident._avatar.variant
	probe.scale = resident._avatar.scale
	current_scene.add_child(probe)
	var checked := 0
	var worst := 0.0
	for leg in resident._legs:
		probe.position = leg.start
		probe.rotation.y = leg.heading
		for arrival in [false, true]:
			for i in 145:
				var edge := 0.001 + i / 120.0
				var time: float = leg.travel_time - edge if arrival else edge
				var walked := resident._distance_at_time(leg, time)
				var route := probe.route_gait(walked, leg.length)
				var amount := clampf(edge / leg.ease_time, 0.0, 1.0)
				probe.position = leg.start.lerp(leg.finish, walked / leg.length)
				probe.walk(walked, amount, leg.length)
				for side in 2:
					var target := probe._route_shoe_target(side, route.x, walked / probe.scale.x, route.y, route.z)
					var ankle := probe._ankles[side].global_transform
					for foot: Vector3 in [Vector3(0, -StreetHuman.SOLE_HEIGHT, 0.069),
							Vector3(0, -StreetHuman.SOLE_HEIGHT, -0.183)]:
						var expected := target.origin + target.basis.orthonormalized() * (foot * probe.scale.x)
						worst = maxf(worst, (ankle * foot).distance_to(expected))
						checked += 1
	probe.free()
	if worst > 0.00025:
		push_error("%s moved a planted or swinging shoe off its original course: %.3f mm" % [marker, worst * 1000.0])
		return false
	print("GSA_OTA_%s_ENDPOINT_FOOTFALLS_PASS %.3f mm across %d heel/toe samples" % [marker, worst * 1000.0, checked])
	return true


func _verify_first_frontage_indexing() -> bool:
	var street := current_scene as Street
	var groups: Array = Street._frontage_meshes.keys()
	if groups.is_empty():
		push_error("Expected actual authored frontage batches")
		return false
	for boxes: Array in groups:
		var mesh: ArrayMesh = street._frontage_mesh(boxes)
		if mesh != Street._frontage_meshes[boxes]["mesh"] or mesh.get_surface_count() != 1 or mesh.surface_get_material(0) != null:
			push_error("Expected reusable frontage geometry without a shared scene material")
			return false
	var cube := [Transform3D.IDENTITY, Vector3(2, 3, 4), 1.0]
	var touching := [Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), Vector3(2, 3, 4), 1.0]
	var tilted := [Transform3D(Basis(Vector3.UP, 0.077), Vector3(1, 2, -5)), Vector3(1.3, 0.7, 2.1), 0.32]
	var flat := [Transform3D(Basis.from_scale(Vector3(2, 0, 2)), Vector3.ZERO), Vector3.ONE, 1.0]
	groups.append([cube, touching])
	groups.append([tilted, cube, tilted])
	groups.append([flat, cube])
	for boxes in groups:
		var reference := street._reference_box_arrays(boxes)
		var actual := street._indexed_frontage_boxes(boxes)
		if reference != actual:
			push_error("Indexed frontage changed vertex order, UVs, normals or exact welded triangles")
			return false
	return true


func _verify_torso_grain_strip() -> bool:
	for pigment: Color in [Color("#646851"), Color("#84754d"), Color("#536267"),
			Color("#735049"), Color("#3a625d"), Color("#585e53"), Color(0.33472, 0.61942, 0.45191)]:
		var original := Image.create(96, 96, false, Image.FORMAT_RGB8)
		var tones := PackedColorArray()
		tones.resize(19)
		# Reproduce the per-pixel grain formula independently of the strip,
		# including its exact blended colors and final partial column block.
		for y in 96:
			var fade := 0.044 * sin(PI * y / 96.0)
			for value in 19:
				var grain := (float(value) - 9.0) / 350.0
				tones[value] = pigment.lightened(fade + maxf(grain, 0.0)).darkened(maxf(-grain, 0.0))
			for x in 96:
				original.set_pixel(x, y, tones[(x * 29 + y * 37 + x * y * 7) % 19])
		var strip := WardrobeGrain._torso_grain_image(pigment)
		if strip.get_size() != original.get_size() or strip.get_format() != original.get_format() \
				or strip.get_data() != original.get_data():
			push_error("Torso strip did not preserve the original garment grain bytes")
			return false
	return true


func _verify_survey_receiver(car: SurveyCar) -> bool:
	var receiver := car.get_node_or_null("SurveyReceiverHousing") as MeshInstance3D
	if receiver == null or receiver.mesh.get_surface_count() != 1:
		push_error("The survey receiver must have one beveled housing surface")
		return false
	var finish := receiver.material_override as StandardMaterial3D
	if finish == null or not finish.vertex_color_use_as_albedo or \
			finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		push_error("The receiver window and shell should share one opaque painted surface")
		return false
	var bounds := receiver.mesh.get_aabb()
	if not receiver.position.is_equal_approx(Vector3(0.0, 0.858, 0.42)) or \
			not SurveyCar.SURVEY_MOUNT.is_equal_approx(receiver.position) or \
			not bounds.position.is_equal_approx(Vector3(-0.115, -0.060, -0.085)) or \
			not bounds.size.is_equal_approx(Vector3(0.23, 0.12, 0.17)):
		push_error("The receiver moved outside the old envelope or calibration origin")
		return false
	var arrays := receiver.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var band_vertices := 0
	for i in positions.size():
		if colors[i].is_equal_approx(Color("#56605a")) and absf(positions[i].y) <= 0.027:
			band_vertices += 1
		if is_equal_approx(positions[i].y, 0.06) and \
				(absf(positions[i].x) > 0.09301 or absf(positions[i].z) > 0.06401):
			push_error("The top of the receiver must taper into a bevel")
			return false
	var triangles := receiver.mesh.get_faces()
	if triangles.size() != 192 or band_vertices < 16:
		push_error("The compact bevel and window band are incomplete")
		return false
	for i in range(0, triangles.size(), 3):
		if (triangles[i + 1] - triangles[i]).cross(triangles[i + 2] - triangles[i]).length_squared() < 1e-10:
			push_error("Receiver surface has a degenerate triangle")
			return false
	print("GSA_OTA_SURVEY_HEAD_HOUSING_PASS")
	return true


func _verify_roof_crossbar_finish(car: SurveyCar) -> bool:
	var shell := car.get_node("SurveyBodyShell") as MeshInstance3D
	var finish := shell.material_override as StandardMaterial3D
	if shell.mesh.get_surface_count() != 1 or finish == null or not finish.vertex_color_use_as_albedo \
			or not SurveyCar.SURVEY_MOUNT.is_equal_approx(Vector3(0, 0.858, 0.42)):
		return _fail("The rack remains part of the original shell and outside the calibration code.")
	var arrays := shell.mesh.surface_get_arrays(0)
	var p := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var c := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var n := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var stops := AABB(Vector3(-0.645, 0.7375, 0.360), Vector3(1.29, 0.065, 0.120)).grow(0.0001)
	var tones := PackedStringArray(["657069", "565e54", "414741", "323b39"])
	var counts := Vector4i.ZERO
	var proof := AABB()
	for i in range(0, indices.size(), 3):
		var mark := tones.find(c[indices[i]].to_html(false))
		if mark < 0 or not stops.has_point(p[indices[i]]):
			continue
		var face := (p[indices[i + 2]] - p[indices[i]]).cross(p[indices[i + 1]] - p[indices[i]]).normalized()
		var center := (p[indices[i]] + p[indices[i + 1]] + p[indices[i + 2]]) / 3.0
		if face.dot(center - Vector3(0.0, 0.770, 0.416)) <= 0.008:
			return _fail("A rack face must point away from the center of its extrusion.")
		for j in range(i, i + 3):
			var k := indices[j]
			if not stops.has_point(p[k]) or c[k].to_html(false) != tones[mark] or c[k].a != 1.0 \
					or (mark == 0 and (n[k].y < 0.999 or not is_equal_approx(p[k].y, 0.8025))) \
					or (mark == 1 and n[k].z < 0.999):
				return _fail("Crossbar finish escaped the original rack faces: %s n=%s mark=%s" % [p[k], n[k], mark])
			proof = AABB(p[k], Vector3.ZERO) if counts == Vector4i.ZERO and j == i else proof.expand(p[k])
		counts[mark] += 1
	if counts != Vector4i(2, 2, 4, 8) or not proof.position.is_equal_approx(Vector3(-0.645,0.7375,0.360)) \
			or not proof.end.is_equal_approx(Vector3(0.645,0.8025,0.480)):
		return _fail("The satin rail change must preserve all sixteen rack faces and their bounds.")
	print("GSA_OTA_SURVEY_CROSSBAR_FINISH_PASS")
	return true


func _verify_roof_skin(car: SurveyCar) -> bool:
	var roof := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if roof == null or roof.mesh.get_surface_count() != 1:
		return _fail("The pressed roof must stay in the opaque survey body batch")
	var data := roof.mesh.surface_get_arrays(0)
	var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var base := Color(car.body_paint)
	var cap := base.lerp(Color("#9d9c82"), 0.66)
	var finish_counts := Vector4i.ZERO
	var bounds := AABB(Vector3(-0.620, 0.6985, -0.620), Vector3(1.240, 0.075, 1.740)).grow(0.0001)
	var roof_points: Dictionary[int, bool] = {}
	var triangles := 0
	for i in range(0, indices.size(), 3):
		if not bounds.has_point(points[indices[i]]) or not bounds.has_point(points[indices[i + 1]]) or \
				not bounds.has_point(points[indices[i + 2]]):
			continue
		triangles += 1
		var top := INF
		var is_underside := true
		for j in range(i, i + 3):
			var index := indices[j]
			roof_points[index] = true
			top = minf(top, points[index].y)
			is_underside = is_underside and normals[index].y < -0.95
		var finish := base.darkened(0.10)
		if is_underside:
			finish = base.darkened(0.37)
			finish_counts.w += 1
		elif top > 0.75:
			finish = cap
			finish_counts.x += 1
		elif top > 0.73:
			finish = cap.darkened(0.105)
			finish_counts.y += 1
		else:
			finish_counts.z += 1
		for j in range(i, i + 3):
			var stored := colors[indices[j]]
			var step := 1.0 / 255.0 + 0.00001 # SurfaceTool packs vertex color to eight bits.
			if absf(stored.r - finish.r) > step or absf(stored.g - finish.g) > step \
					or absf(stored.b - finish.b) > step or stored.a != 1.0:
				return _fail("The enamel finish must stay within the existing roof faces")
	var crowns := 0
	var stepped_edge := 0
	var underside := 0
	for index in roof_points:
		var point := points[index]
		var n := normals[index]
		if is_equal_approx(point.y, 0.7735) and n.y > 0.95:
			if absf(point.x) > 0.002 or absf(point.z - 0.25) > 0.002:
				return _fail("The roof crown must recede at its edges")
			crowns += 1
		if is_equal_approx(absf(point.x), 0.620) and is_equal_approx(point.y, 0.738) and n.y > 0.40 and absf(n.x) > 0.17:
			stepped_edge += 1
		if is_equal_approx(point.y, 0.6985) and n.y < -0.95:
			underside += 1
	if crowns < 4 or stepped_edge < 4 or triangles != 48 or underside < 9:
		return _fail("The roof must have the folded edge, single crown, and stock headroom")
	if finish_counts != Vector4i(8, 16, 16, 8):
		return _fail("Keep the original paint boundaries around the new cap")
	print("GSA_OTA_SURVEY_ROOF_ENAMEL_PASS")
	print("GSA_OTA_SURVEY_ROOF_SKIN_PASS")
	return true


func _verify_door_mirrors(car: SurveyCar) -> bool:
	var closed_bounds: Array[AABB] = []
	for side in 2:
		var hinge := car.get_node("LeftFrontDoor" if side == 0 else "RightFrontDoor") as Node3D
		var mirror := hinge.get_node_or_null("DoorMirror") as MeshInstance3D
		if mirror == null or mirror.mesh.get_surface_count() != 1:
			push_error("Each hinge must carry a single door-mirror surface")
			return false
		var finish := mirror.material_override as StandardMaterial3D
		if finish == null or not finish.vertex_color_use_as_albedo or \
				finish.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			push_error("Mirror housing, stalk and insert must use one opaque finish")
			return false
		var relative := car.global_transform.affine_inverse() * mirror.global_transform
		var box := relative * mirror.mesh.get_aabb()
		closed_bounds.append(box)
		if box.position.x < -0.92501 or box.end.x > 0.92501 or \
				box.position.y < 0.29499 or box.end.y > 0.40501 or \
				box.position.z < -0.73501 or box.end.z > -0.58499:
			push_error("Door mirror leaves its original closed envelope")
			return false
		var arrays := mirror.mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var glass := 0
		for i in positions.size():
			if colors[i].is_equal_approx(Color("#8b9b96")):
				if normals[i].dot(Vector3.BACK) < 0.995 or not is_equal_approx(positions[i].z, -0.594):
					push_error("Mirror insert must sit behind the lip and face rearward")
					return false
				glass += 1
		var faces := mirror.mesh.get_faces()
		if faces.size() != 216 or glass != 8:
			push_error("Mirror must use 72 triangles and a full octagonal insert per door")
			return false
		for i in range(0, faces.size(), 3):
			if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() < 1e-10:
				push_error("Mirror has a degenerate triangle")
				return false
		var local := mirror.transform
		var tip := box.get_center()
		car.set_front_door_open(side, 1.0)
		var opened := car.global_transform.affine_inverse() * mirror.global_transform
		var moved := opened * relative.affine_inverse() * tip
		if moved.distance_to(tip) < 0.10 or not mirror.transform.is_equal_approx(local):
			push_error("Mirror must move rigidly with its production hinge")
			return false
		car.set_front_door_open(side, 0.0)
	if not closed_bounds[0].size.is_equal_approx(closed_bounds[1].size) or \
			not is_equal_approx(closed_bounds[0].position.x, -closed_bounds[1].end.x):
		push_error("Door mirrors should be symmetric when closed")
		return false
	print("GSA_OTA_SURVEY_DOOR_MIRROR_PASS")
	return true


func _verify_hatch_wiper(car: CharacterBody3D) -> bool:
	var shell := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if shell == null or shell.mesh.get_surface_count() != 1:
		return _fail("Keep the hatch wiper in the opaque survey body surface")
	var faces := shell.mesh.get_faces()
	var triangles := 0
	var blade_min := INF
	var blade_max := -INF
	for i in range(0, faces.size(), 3):
		var contained := true
		for j in 3:
			var p := faces[i + j]
			var gap := p.z - lerpf(1.36, 1.12, inverse_lerp(0.278, 0.726, p.y))
			if p.x < -0.30 or p.x > 0.49 or p.y < 0.299 or p.y > 0.446 or gap < 0.005 or gap > 0.017:
				contained = false
				break
		if contained:
			triangles += 1
			for j in 3:
				blade_min = minf(blade_min, faces[i + j].x)
				blade_max = maxf(blade_max, faces[i + j].x)
	if triangles != 8 or blade_min > -0.26 or blade_max < 0.46:
		return _fail("The hatch wiper needs an exterior parked arm and blade: %d/8 triangles" % triangles)
	print("Survey hatch wiper: %d triangles stand just outside the existing glass." % triangles)
	print("GSA_OTA_SURVEY_HATCH_WIPER_PASS")
	return true


func _verify_equipment_tray(car: CharacterBody3D) -> bool:
	var shell := car.get_node_or_null("SurveyBodyShell") as MeshInstance3D
	if shell == null or shell.mesh.get_surface_count() != 1 or shell.material_override.next_pass != null:
		return _fail("Stowed equipment must share the original opaque body batch")
	var faces := shell.mesh.get_faces()
	var cases := [0, 0]
	var straps := [0, 0]
	for i in range(0, faces.size(), 3):
		var contained := true
		var side := 0 if faces[i].x < 0.0 else 1
		for corner in 3:
			var p := faces[i + corner]
			if p.y < 0.302 or p.y > 0.507 or absf(p.x) > 0.57 or p.z < 0.70 or p.z > 1.16 \
					or (0 if p.x < 0.0 else 1) != side:
				contained = false
				break
		if not contained:
			continue
		# Count the two new narrow webbing strips separately; the
		# original 46 triangles per case remain exact.
		var strap_side := 0 if faces[i].x < -0.315 else 1
		var strap_x := -0.315 + (-0.108 if strap_side == 0 else 0.108)
		var is_strap := side == 0
		for corner in 3:
			var p := faces[i + corner]
			if absf(p.x - strap_x) > 0.01701 or p.y < 0.30499 or p.y > 0.48401 or absf(p.z - 0.943) > 0.20701:
				is_strap = false
				break
		if is_strap:
			if (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared() < 1e-10:
				return _fail("Degenerate cargo strap face")
			straps[strap_side] += 1
		else:
			cases[side] += 1
	if cases != [46, 46] or straps != [10, 10]:
		return _fail("The two original cases and two narrow straps must fit below and inside the rear glass: %s, %s" % [cases,straps])
	print("GSA_OTA_SURVEY_CARGO_TRAY_STRAPS_PASS 10 10")
	if car.find_children("*", "CollisionShape3D", false, false).size() != 1:
		return _fail("Stowed visual gear must not change collision")
	print("Survey rear tray: two 46-triangle equipment cases in one body surface.")
	print("GSA_OTA_SURVEY_CARGO_TRAY_PASS")
	return true


func _verify_seatbacks(car: SurveyCar) -> bool:
	var left := car.get_node_or_null("LeftClothSeatback") as MeshInstance3D
	var right := car.get_node_or_null("RightClothSeatback") as MeshInstance3D
	if left == null or right == null or left.mesh != right.mesh or left.mesh.get_surface_count() != 1:
		push_error("Both cloth seatbacks must use the same batched shape")
		return false
	if not left.position.is_equal_approx(Vector3(-0.32, 0.0, 0.0)) or \
			not right.position.is_equal_approx(Vector3(0.32, 0.0, 0.0)):
		push_error("Upholstery must not move the seats inside the cabin")
		return false
	var box := left.mesh.get_aabb()
	if box.position.x < -0.21501 or box.end.x > 0.21501 or \
			box.position.y < 0.01199 or box.end.y > 0.50501 or \
			box.position.z < 0.46499 or box.end.z > 0.62501:
		push_error("Cloth backs and headrests must stay within the former cabin clearance")
		return false
	var finish := left.material_override as StandardMaterial3D
	if finish == null or finish.roughness < 0.85 or not finish.vertex_color_use_as_albedo:
		push_error("Cloth should be visibly matte with panel shading")
		return false
	var arrays := left.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var post_signs := {}
	var crown_extent := 0.0
	var back_lip := 0
	var cloth_face := 0
	var center_panel := 0
	var bolsters := Vector2i.ZERO
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in positions.size():
		var v := positions[i]
		if is_equal_approx(v.y, 0.065) or is_equal_approx(v.y, 0.313):
			var shade := Vector3(colors[i].r, colors[i].g, colors[i].b)
			var pad := Color("#443f36").lightened(0.10)
			if normals[i].z > 0.99 and shade.distance_to(Vector3(pad.r, pad.g, pad.b)) < 0.008:
				back_lip += 1
			var fabric := Color("#5f6156")
			if normals[i].z < -0.99 and shade.distance_to(Vector3(fabric.r, fabric.g, fabric.b)) < 0.008:
				cloth_face += 1
			var front := 0.477 if is_equal_approx(v.y, 0.065) else 0.475
			if absf(v.z - (front + 0.018)) < 0.00001 and absf(v.x) < 0.13 and normals[i].z < -0.97:
				center_panel += 1
			if absf(v.z - front) < 0.00001 and absf(v.x) > 0.15 and normals[i].z < -0.7:
				if v.x < 0:
					bolsters.x += 1
				else:
					bolsters.y += 1
		if colors[i].is_equal_approx(Color("#7b8072")):
			post_signs[signf(v.x)] = true
		if is_equal_approx(v.y, 0.505):
			crown_extent = maxf(crown_extent, absf(v.x))
	if post_signs.size() != 2 or not is_equal_approx(crown_extent, 0.092):
		push_error("The narrowed headrest crown must sit on two separate rails")
		return false
	var faces := left.mesh.get_faces()
	if faces.size() != 540:
		push_error("A cloth seatback needs 180 batched upholstery triangles")
		return false
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() < 1e-10:
			push_error("Seatback has a degenerate triangle")
			return false
	if back_lip < 4 or cloth_face < 4 or center_panel < 4 or bolsters.x < 2 or bolsters.y < 2:
		return _fail("Work seats need contrasting cloth faces and rear padding using the original rings")
	print("GSA_OTA_SURVEY_SEAT_BACKREST_BOLSTERS_PASS")
	print("GSA_OTA_SURVEY_SEAT_CLOTH_PASS")
	print("GSA_OTA_SURVEY_UPHOLSTERY_PASS")
	return true


func _verify_wheel_fenders(car: SurveyCar) -> bool:
	var fenders := car.get_node_or_null("SurveyWheelFenders") as MeshInstance3D
	if fenders == null or fenders.mesh.get_surface_count() != 1:
		push_error("Four wheel openings must use one batched fender mesh")
		return false
	var finish := fenders.material_override as StandardMaterial3D
	if finish == null or not finish.vertex_color_use_as_albedo:
		push_error("The liner and paint must share the fender surface")
		return false
	var collider: Array[Node] = car.find_children("*", "CollisionShape3D", false, false)
	if collider.size() != 1 or not (collider[0].shape as BoxShape3D).size.is_equal_approx(Vector3(1.73, 1.24, 3.82)):
		push_error("Wheel cuts are art only and must not alter collision")
		return false
	var faces := fenders.mesh.get_faces()
	if faces.size() != 624:
		push_error("Four arches with liners should use 208 art triangles")
		return false
	for i in range(0, faces.size(), 3):
		if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length_squared() < 1e-10:
			push_error("Fender has a degenerate triangle")
			return false
	for side: float in [-1.0, 1.0]:
		for axle: float in [-1.2, 1.2]:
			var empty := _fender_distance(faces, Vector3(side, 0.03, axle + 0.055), Vector3(-side, 0, 0))
			var paint := _fender_distance(faces, Vector3(side, 0.076, axle + 0.005), Vector3(-side, 0, 0))
			var liner := _fender_distance(faces, Vector3(side * 0.846, 0.030, axle + 0.005), Vector3.UP)
			if empty < 0.4 or paint < 0.10 or paint > 0.14 or liner < 0.035 or liner > 0.043:
				push_error("Expected an open tire silhouette, paint above it and a recessed liner")
				return false
	print("GSA_OTA_SURVEY_WHEEL_OPENINGS_PASS")
	return _verify_survey_lower_trim(car, fenders)


func _verify_survey_lower_trim(car: SurveyCar, fenders: MeshInstance3D) -> bool:
	var graphite := Color("#485747")
	var parts: Array[MeshInstance3D] = [fenders, car.get_node("SurveyBodyShell"),
		car.get_node("LeftFrontDoor/DoorPanel"), car.get_node("RightFrontDoor/DoorPanel")]
	var want := [336, 24, 48, 48]
	for part_index in parts.size():
		var part := parts[part_index]
		if part.mesh.get_surface_count() != 1:
			return _fail("The survey wagon’s lower trim must not add a surface.")
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		var found := 0
		for index in indices:
			if not colors[index].is_equal_approx(graphite):
				continue
			if vertices[index].y > 0.0801:
				return _fail("Lower trim escaped past the survey wagon’s beltline.")
			found += 1
		if found != want[part_index]:
			return _fail("The same graphite tone must reach each door seam, wheel arch and fixed lower body.")
	print("Survey wagon lower trim: graphite across four existing opaque surfaces.")
	print("GSA_OTA_SURVEY_LOWER_TRIM_PASS")
	return true


func _fender_distance(faces: PackedVector3Array, base: Vector3, ray: Vector3) -> float:
	var closest := INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(base, ray, faces[i], faces[i + 1], faces[i + 2])
		if hit is Vector3:
			closest = minf(closest, base.distance_to(hit))
	return closest


func _verify_batched_street_winding() -> bool:
	# Collision survives an inward-facing mesh, so inspect the production
	# triangle order and the explicit normal on each rendered surface.
	for entry in [["ground", current_scene], ["depot", current_scene.get_node("DepotLoadingFront")],
			["outer blocks", current_scene.get_node("OuterBlocks")]]:
		var surface_count := 0
		for piece in entry[1].get_children():
			if not piece is MeshInstance3D or not piece.mesh is ArrayMesh:
				continue
			var material := piece.material_override as BaseMaterial3D
			if material == null or material.cull_mode != BaseMaterial3D.CULL_BACK:
				continue
			for surface_index in piece.mesh.get_surface_count():
				var arrays: Array = piece.mesh.surface_get_arrays(surface_index)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				for i in range(0, indices.size(), 3):
					var a := vertices[indices[i]]
					var b := vertices[indices[i + 1]]
					var c := vertices[indices[i + 2]]
					if (b - a).cross(c - a).dot(normals[indices[i]]) >= 0.0:
						return _fail("A batched %s exterior faces inward" % entry[0])
				if not indices.is_empty():
					surface_count += 1
		if surface_count == 0:
			return _fail("No culled batch found for %s" % entry[0])
	print("GSA_OTA_BATCHED_STREET_WINDING_PASS")
	return true


func _verify_character_sky_bounce() -> bool:
	var rig := current_scene.get_node_or_null("CastSkyBounce")
	if rig == null:
		return _fail("Street cast is missing its sky fill")
	var lights: Array[DirectionalLight3D] = []
	var energy := 0.0
	for child in rig.get_children():
		if not child is DirectionalLight3D:
			return _fail("Street cast fill has an unexpected child")
		var light := child as DirectionalLight3D
		if light.shadow_enabled or light.light_cull_mask != StreetHuman.SKY_BOUNCE_LAYER or light.light_specular != 0.0:
			return _fail("Character fill should be diffuse and restricted to the cast")
		energy += light.light_energy
		lights.append(light)
	if lights.size() != 2 or energy > 0.30:
		return _fail("Character fill exceeded its two-light budget")
	# A cast-only lamp on the wrong side still passes the layer check. Inspect
	# effective diffuse incidence for both routes and plausible glance angles.
	var minimum_incidence := INF
	for direction in [Vector3.FORWARD, Vector3.BACK]:
		for yaw in [-25.0, 0.0, 25.0]:
			var face_normal: Vector3 = direction.rotated(Vector3.UP, deg_to_rad(yaw))
			var incidence := 0.0
			for light in lights:
				incidence += light.light_energy * maxf(0.0, face_normal.dot(light.global_basis.z.normalized()))
			minimum_incidence = minf(minimum_incidence, incidence)
	if minimum_incidence < 0.06:
		return _fail("One sidewalk heading or glance has no useful character fill")
	print("Minimum two-heading cast fill incidence: %.3f" % minimum_incidence)
	var character_pieces := 0
	for mesh: GeometryInstance3D in current_scene.find_children("*", "GeometryInstance3D", true, false):
		var ancestor: Node = mesh.get_parent()
		while ancestor != null and not ancestor is StreetHuman:
			ancestor = ancestor.get_parent()
		var cast_piece := ancestor != null
		if bool(mesh.layers & StreetHuman.SKY_BOUNCE_LAYER) != cast_piece or mesh.layers & 1 == 0:
			return _fail("Street sky bounce changed visibility or lit the wrong geometry: " + str(mesh.get_path()))
		character_pieces += int(cast_piece)
	if character_pieces < 100:
		return _fail("Character fill audit missed the active cast")
	print("GSA_OTA_CHARACTER_SKY_BOUNCE_PASS %d cast pieces, no scenery" % character_pieces)
	return true


func _verify_street_humans(walker: Node3D) -> bool:
	var sample: Array[StreetHuman] = [walker.get_node("StreetHuman")]
	for pedestrian in current_scene.get_node("Pedestrians").get_children():
		sample.append(pedestrian.get_node("StreetHuman"))
	var triangle_count := 0
	var iris_triangle_delta := 0
	var lenses_triangle_delta := 0
	var outfits := {}
	var heads := {}
	var headwear := {}
	for model in sample:
		outfits[model.outfit_id] = true
		heads[model.face_id] = true
		headwear[model.headwear_id] = true
		if not _verify_head_silhouette(model) or not _verify_hair_paint(model):
			return false
		if model.surveyor and not _verify_field_hairline(model):
			return false
		if not _verify_face_tones(model) or not _verify_face_paint(model) or not _verify_brow_notice(model) or not _verify_knee_cloth(model) or not _verify_arm_cloth(model):
			return false
		var hips_before := model._hips[0].rotation.x
		model.stride(PI / 2.0, 1.0, 0.4)
		if is_equal_approx(hips_before, model._hips[0].rotation.x) or model._knees[0].rotation.x >= 0.0:
			return _fail("Street character lost articulated legs")
		model.stride(0.0, 0.0, 0.4)
		for part in model.find_children("*", "MeshInstance3D", true, false):
			if not part.mesh is ArrayMesh:
				return _fail("The street character still uses untapered primitive parts")
			triangle_count += floori(part.mesh.get_faces().size() / 3.0)
		var lenses := model.find_child("CommuterGlassesLenses", true, false) as MeshInstance3D
		if model.face_id == 2:
			if lenses == null or lenses.mesh.get_faces().size() != 48:
				return _fail("Only the commuter needs sixteen transparent lens facets")
			lenses_triangle_delta += 16
		elif lenses != null:
			return _fail("Glasses lens geometry leaked to another resident")
		# Explicitly bound only the extra, clipped iris facets; the old
		# 24k scene budget still applies to all original cast geometry.
		for eye in 2:
			var lid: MeshInstance3D = model._eye_marks[eye*2]
			var spacing: float = [0.033,0.035,0.034,0.035,0.036,0.032][model.face_id]
			var side := -1.0 if eye==0 else 1.0
			var center := Vector2(side*spacing+float(model._eye_step)*StreetHuman.IRIS_TRAVEL/StreetHuman.EYE_STEPS,
				model._eye_line_y+0.00015)
			var original := model._round_iris_sample_arrays(center,lid.mesh.get_faces(),false)
			iris_triangle_delta += floori(model._irises[eye].mesh.get_faces().size()/3.0) - floori(original[Mesh.ARRAY_INDEX].size()/3.0)
	if outfits.size() != sample.size() or not outfits.has("survey vest"):
		return _fail("The surveyor and all five pedestrians need distinct outfits")
	print("GSA_OTA_STREET_WARDROBE_PASS ", outfits.keys())
	if heads.size() != sample.size() or not heads.has(0):
		return _fail("The street cast reused the same head profile")
	print("GSA_OTA_STREET_FACES_PASS ", heads.keys())
	print("GSA_OTA_NATURAL_FACE_TONES_PASS")
	if headwear.size() != sample.size() or not headwear.has("field cap"):
		return _fail("The cast reused the same hair or hat")
	print("GSA_OTA_HEADWEAR_SILHOUETTES_PASS")
	print("GSA_OTA_DIRECTIONAL_HAIR_PAINT_PASS")
	if not _verify_cast_builds(sample) or not _verify_resident_gaits(sample) or not _verify_resident_elbow_follow(sample) or not _verify_dock_arm_clearance(sample) or not _verify_shaped_torso(sample) or not _verify_cast_blinks(sample) or not _verify_shoulder_seams(sample) or \
			not _verify_trouser_patterns(sample) or not _verify_workwear_drape(sample) or not _verify_survey_vest(sample[0]) or not _verify_quilt_baffles(sample) or not _verify_cast_footwear(sample) or not _verify_face_sculpt(sample) or \
			not _verify_lip_contours(sample) or not _verify_shaped_ears(sample) or not _verify_neckline(sample) or \
			not _verify_work_jacket(sample[1]) or not _verify_commuter_shell(sample[2]) or \
			not _verify_track_jacket(sample[4]):
		return false
	if triangle_count <= 0 or triangle_count-iris_triangle_delta-lenses_triangle_delta > 24000 or lenses_triangle_delta != 16 or iris_triangle_delta <= 0 or iris_triangle_delta > 80:
		return _fail("Street character meshes exceeded their low-poly geometry budget")
	print("GSA_OTA_IRIS_GEOMETRY_ALLOWANCE_PASS ",iris_triangle_delta)
	print("GSA_OTA_GLASSES_LENS_GEOMETRY_ALLOWANCE_PASS ", lenses_triangle_delta)
	print("GSA_OTA_CONTINUOUS_KNEE_CLOTH_PASS")
	print("GSA_OTA_CONTINUOUS_TROUSER_NORMALS_PASS")
	print("GSA_OTA_CONTINUOUS_ARM_CLOTH_PASS")
	print("GSA_OTA_CONTINUOUS_ARM_NORMALS_PASS")
	print("GSA_OTA_RELAXED_HANDS_PASS")
	print("GSA_OTA_STREET_HUMANS_PASS ", triangle_count, " triangles for ", sample.size(), " characters")
	if _capture_dir.is_empty():
		return true
	return await _capture_shaded_faces(sample) and await _capture_character_lineup(sample)


func _capture_shaded_faces(sample: Array[StreetHuman]) -> bool:
	# Use street ambient in isolation from the sun, then capture the identical
	# pose and camera with the real fill rig off/on. A neutral wall strip uses
	# the default geometry layer and must not change between the two renders.
	var view := SubViewport.new()
	view.size = Vector2i(720, 300)
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var stage := WorldEnvironment.new()
	var street_environment: WorldEnvironment = current_scene.find_children("*", "WorldEnvironment", false, false)[0]
	stage.environment = street_environment.environment.duplicate()
	view.add_child(stage)
	var sky_fill := current_scene.get_node("CastSkyBounce").duplicate() as Node3D
	view.add_child(sky_fill)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.56
	view.add_child(camera)
	camera.make_current()
	var figures: Array[StreetHuman] = []
	for index in [0, 2, 3]:
		var original := sample[index]
		var figure := StreetHuman.new()
		figure.jacket = original.jacket
		figure.trousers = original.trousers
		figure.skin = original.skin
		figure.hair = original.hair
		figure.variant = original.variant
		figure.surveyor = original.surveyor
		view.add_child(figure)
		figures.append(figure)
		figure.stride(0.0, 0.0, 0.0)
	var wall := MeshInstance3D.new()
	var panel := BoxMesh.new()
	panel.size = Vector3(0.12, 0.6, 0.12)
	wall.mesh = panel
	view.add_child(wall)
	for heading in [0, 180]:
		for i in figures.size():
			var figure := figures[i]
			figure.rotation_degrees.y = heading
			figure.position.x = (1 - i) * 0.32 * (1 if heading == 0 else -1)
		var front := -1.0 if heading == 0 else 1.0
		camera.position = Vector3(0, 1.585, front * 4.0)
		camera.look_at(Vector3(0, 1.585, 0))
		wall.position = Vector3(0.61 * front, 1.585, 0)
		var without: Image
		for enabled in [false, true]:
			sky_fill.visible = enabled
			for frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			var label := "on" if enabled else "off"
			if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-shaded-face-%d-%s.png" % [heading, label])) != OK:
				view.queue_free()
				return _fail("Could not render shaded faces in both sidewalk directions")
			if not enabled:
				without = image
				continue
			var panel_area := Rect2i(670, 50, 30, 200)
			if image.get_region(panel_area).get_data() != without.get_region(panel_area).get_data():
				view.queue_free()
				return _fail("Character fill changed the shaded control panel")
			var portraits := Rect2i(100, 30, 520, 245)
			if image.get_region(portraits).get_data() == without.get_region(portraits).get_data():
				view.queue_free()
				return _fail("Character fill made no rendered difference in one heading")
	view.queue_free()
	return true


func _verify_cast_builds(sample: Array[StreetHuman]) -> bool:
	var low := Vector4(INF, INF, INF, INF)
	var high := -low
	var cast := {}
	for model in sample:
		var torso: MeshInstance3D = model._body.get_node_or_null("StreetTorso")
		if torso == null:
			return _fail("The street cast has no fitted torso geometry")
		var shoulder := Vector3.ZERO
		var waist := Vector3.ZERO
		var chest := Vector3.ZERO
		for point: Vector3 in torso.mesh.get_faces():
			if absf(point.y - 1.363) < 0.001:
				shoulder.x = maxf(shoulder.x, absf(point.x))
			elif absf(point.y - 1.035) < 0.001:
				waist.x = maxf(waist.x, absf(point.x))
			elif absf(point.y - 1.317) < 0.001:
				chest.z = maxf(chest.z, absf(point.z + 0.008))
		var hip_span := absf(model._hips[1].position.x - model._hips[0].position.x)
		var dimensions := Vector4(2.0 * shoulder.x, 2.0 * waist.x, hip_span, 2.0 * chest.z)
		if minf(minf(dimensions.x, dimensions.y), minf(dimensions.z, dimensions.w)) <= 0.1:
			return _fail("A body profile lost its proper chest, waist or pelvis")
		for side in 2:
			var sleeve := model._shoulders[side]
			if absf(sleeve.position.x) >= shoulder.x or not is_equal_approx(model._hips[side].position.y, StreetHuman.HIP_HEIGHT):
				return _fail("Body profile detached a shoulder or moved planted-foot rig height")
		cast[dimensions.snapped(Vector4.ONE * 0.001)] = true
		low = low.min(dimensions)
		high = high.max(dimensions)
	if cast.size() != sample.size() or high.x < low.x * 1.35 or high.y < low.y * 1.32 or \
			high.z < low.z * 1.24 or high.w < low.w * 1.26:
		return _fail("Cast dimensions were too similar to distinguish their outlines")
	if not _verify_waist_cloth(sample):
		return false
	print("GSA_OTA_DISTINCT_BODY_BUILDS_PASS")
	print("Visual shoulder span %.3f–%.3f m, waist %.3f–%.3f m, chest depth %.3f–%.3f m" %
		[low.x, high.x, low.y, high.y, low.w, high.w])
	return true


func _verify_resident_elbow_follow(sample: Array[StreetHuman]) -> bool:
	var tested := 0
	for a in sample:
		if a.surveyor or a.variant not in [2, 3]:
			continue
		for side in 2:
			var expected := 0.29 if a.variant == 2 else 0.20
			var center := PI - PI * side
			var t := 1.5 * PI - PI * side
			var shoulder_peak := -INF
			var elbow_peak := -INF
			var shoulder_phase := 0.0
			var phases := PackedFloat64Array()
			var elbows := PackedFloat64Array()
			# Measure the midpoint at half height, since the eased apex is flat at quaternion precision.
			for k in range(-270, 311):
				var p := t + k * 0.01
				a._swing_upper_body(p, 1.0, true)
				var shoulder := a._shoulders[side].rotation.x
				var elbow := a._arm_rigs[side].get_bone_pose_rotation(1).get_angle()
				if shoulder > shoulder_peak:
					shoulder_peak = shoulder
					shoulder_phase = p
				elbow_peak = maxf(elbow_peak, elbow)
				phases.append(p)
				elbows.append(elbow)
			a._swing_upper_body(center + expected - 0.015, 1.0, true)
			var before := a._arm_rigs[side].get_bone_pose_rotation(1).get_angle()
			a._swing_upper_body(center + expected + 0.015, 1.0, true)
			var after := a._arm_rigs[side].get_bone_pose_rotation(1).get_angle()
			var threshold := (elbow_peak + elbows[0]) * 0.5
			var start := INF
			var finish := -INF
			for k in elbows.size():
				if elbows[k] > threshold:
					start = minf(start, phases[k])
					finish = maxf(finish, phases[k])
			var observed := (start + finish) * 0.5 - shoulder_phase
			if finish <= start or absf(observed - expected) > 0.025 or absf(after - before) > 0.0004:
				return _fail("Walking elbow lost its delayed ease in %s." % a.outfit_id)
			print("Elbow follow-through %s side %d: %.3f rad lag, %.5f rad rise through neutral." %
				[a.outfit_id, side, observed, absf(after - before)])
			tested += 1
		a.stride(0.0, 0.0, 0.0)
	if tested != 4:
		return _fail("Expected both elbows of the dock and track residents")
	print("GSA_OTA_RESIDENT_ELBOW_FOLLOW_PASS")
	return true


func _verify_dock_arm_clearance(sample: Array[StreetHuman]) -> bool:
	var checked := 0
	var peak := 0.0
	for a in sample:
		if a.surveyor or a.variant != 2:
			continue
		for side in 2:
			var shoulder := a._shoulders[side]
			var rest_roll := a._shoulder_rest[side].basis.orthonormalized().get_euler().z
			var direction := -1.0 if side == 0 else 1.0
			var front_phase := 1.5 * PI - PI * side
			a._swing_upper_body(front_phase, 1.0, true)
			var roll := direction * (shoulder.rotation.z - rest_roll)
			var forward_palm := a._body.to_local(a.wheel_palm_position(side))
			shoulder.rotation.z = rest_roll
			var straight_palm := a._body.to_local(a.wheel_palm_position(side))
			var clearance := direction * (forward_palm.x - straight_palm.x)
			if not is_equal_approx(roll, 0.081) or clearance < 0.036 or clearance > 0.050:
				return _fail("The dock worker's forward hand needs modest outward clearance.")
			peak = maxf(peak, clearance)
			a._swing_upper_body(front_phase, 0.0, true)
			if not is_equal_approx(shoulder.rotation.z, rest_roll):
				return _fail("The dock worker kept the walking arm spread at a stop.")
			a._swing_upper_body(front_phase, 1.0, true)
			a.stride(0.0, 0.0, 0.0)
			if not is_equal_approx(shoulder.rotation.z, rest_roll):
				return _fail("Walking arm clearance leaked into a different pose.")
			checked += 1
	if checked != 2:
		return _fail("Expected both dock worker arms.")
	print("Dock arm swing: %.1f mm outward palm clearance, lost at a stop." % (peak * 1000.0))
	print("GSA_OTA_DOCK_ARM_CLEARANCE_PASS")
	return true


func _verify_resident_gaits(sample: Array[StreetHuman]) -> bool:
	var left_amplitudes: Array[float] = []
	var torso_lean: Array[float] = []
	var loaded_shift := Vector2(INF, 0.0)
	for variant in range(1, sample.size()):
		var model := sample[variant]
		for side in 2:
			model._shoulders[side].transform = model._shoulder_rest[side]
		var stride_length := (0.90 + float(model.variant % 5) * 0.025) * model.scale.x
		var high := Vector2(-INF, -INF)
		var low := Vector2(INF, INF)
		var min_elbow := INF
		var hip_turn := Vector2.ZERO
		for step in 24:
			model.walk(stride_length * float(step) / 24.0, 1.0)
			var hips := model._leg_rig.rotation.y
			hip_turn = Vector2(minf(hip_turn.x, hips), maxf(hip_turn.y, hips))
			if variant == 2:
				var palm := model._body.to_local(model.wheel_palm_position(0))
				if palm.distance_to(StreetHuman.COMMUTER_STRAP_REACH) > 0.003:
					return _fail("The commuter's walking hand drifts away from the strap")
			if absf(hips) > 0.025 and hips * model._body.rotation.y >= 0.0:
				return _fail("Hips and shoulders turn together in %s" % model.outfit_id)
			var arms := Vector2(model._shoulders[0].rotation.x, model._shoulders[1].rotation.x)
			high = high.max(arms)
			low = low.min(arms)
			min_elbow = minf(min_elbow, model._arm_rigs[0].get_bone_pose_rotation(1).get_angle())
		if hip_turn.x > -0.050 or hip_turn.y < 0.050 or hip_turn.y > 0.130:
			return _fail("Walking hips froze or turned too far in %s" % model.outfit_id)
		var amplitude := (high - low) * 0.5
		left_amplitudes.append(amplitude.x)
		torso_lean.append(-model._body.rotation.x)
		var test_distance := stride_length * 0.23
		model.walk(test_distance, 1.0)
		var expected: Array[Transform3D] = [model._shoulders[0].transform, model._shoulders[1].transform]
		model.seated_at_wheel(0.65, Vector3(-0.18, 1.29, -0.39), Vector3(0.18, 1.29, -0.39))
		model.walk(test_distance, 1.0)
		for side in 2:
			if not model._shoulders[side].transform.is_equal_approx(expected[side]):
				return _fail("A seated reach leaked into the next walking pose")
		if variant == 2 and (amplitude.x >= 0.42 * amplitude.y or min_elbow < 0.39):
			return _fail("The commuter still swings the strap-side arm like the other arm")
		if variant == 2 and not _verify_commuter_reach_handoff(model):
			return false
		var waist := Vector3.UP * StreetHuman.HIP_HEIGHT
		var chest := Vector3.UP * 1.36
		for side in 2:
			var load_time := StreetHuman.STANCE_FRACTION * 0.5 + float(side) * 0.5
			model.walk(stride_length * load_time, 1.0)
			var shift := (model._body.transform * chest).x
			var intended := -1.0 if side == 0 else 1.0
			loaded_shift.x = minf(loaded_shift.x, shift * intended)
			loaded_shift.y = maxf(loaded_shift.y, shift * intended)
			if shift * intended < 0.011 or shift * intended > 0.034:
				return _fail("Chest did not move over the supporting side in %s: %.3f m" %
					[model.outfit_id, shift])
			if (model._body.transform * waist).distance_to(model._leg_rig.transform * waist) > 0.001:
				return _fail("The walking weight transfer pulled the jacket away from its waist pivot")
		model.walk(stride_length * 0.2, 0.0)
		if variant == 2 and model._body.to_local(model.wheel_palm_position(0)).y > 0.95:
			return _fail("The commuter's strap pose leaked into the idle arm")
		if model._body.rotation.length() > 0.001 or absf(model._leg_rig.rotation.y) > 0.001 or \
			absf(model._shoulders[0].rotation.x) > 0.001:
			return _fail("Walking attitude did not release before a stop")
		model.stride(0.0, 0.0, 0.0)
	if left_amplitudes[2] < left_amplitudes[4] + 0.14 or \
			torso_lean[3] - torso_lean[4] < 0.11:
		return _fail("Upper-body walking silhouettes lack distinct carriage")
	print("Resident walks: strap side %.2f rad vs dock %.2f rad; track/vest lean difference %.2f rad" %
		[left_amplitudes[1], left_amplitudes[2], torso_lean[3] - torso_lean[4]])
	print("Loaded chest shift over support: %.1f–%.1f mm" % [loaded_shift.x * 1000.0, loaded_shift.y * 1000.0])
	print("GSA_OTA_RESIDENT_GAIT_VARIATION_PASS")
	return true


func _verify_commuter_reach_handoff(model: StreetHuman) -> bool:
	# Across the threshold, the palm may hardly move even if the
	# upper arm snaps into a different bend plane. Check both directions
	# and more than one underlying walk phase, not only strap contact.
	for phase in [0.09, 0.37, 0.63, 0.86]:
		for reverse in [false, true]:
			var previous := Quaternion.IDENTITY
			var previous_elbow := Vector3.ZERO
			var previous_palm := Vector3.ZERO
			for step in 13:
				var amount := 0.33 + 0.029 * float(12 - step if reverse else step)
				model.walk(phase, amount)
				var shoulder := model._shoulders[0].basis.orthonormalized().get_rotation_quaternion()
				var rig := model._arm_rigs[0]
				var elbow := model._body.to_local(rig.to_global(rig.get_bone_pose(1).origin))
				var palm := model._body.to_local(model.wheel_palm_position(0))
				if step > 0 and (previous.angle_to(shoulder) > deg_to_rad(12.0) or
						previous_elbow.distance_to(elbow) > 0.039 or previous_palm.distance_to(palm) > 0.045):
					return _fail("The commuter's strap arm snapped during the swing-to-grip handoff")
				previous = shoulder
				previous_elbow = elbow
				previous_palm = palm
	print("GSA_OTA_COMMUTER_REACH_HANDOFF_PASS")
	return true


func _verify_shaped_torso(sample: Array[StreetHuman]) -> bool:
	var max_seam := 0.0
	for model in sample:
		var torso: MeshInstance3D = model._body.get_node("StreetTorso")
		var arrays := torso.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var shared := {}
		var shoulder_y := model._shoulder_rest[0].origin.y
		var shoulder_x := absf(model._shoulder_rest[0].origin.x)
		var left := false
		var right := false
		for i in points.size():
			var point := points[i]
			if point.y < 1.158 or point.y >= 1.479:
				continue # The end caps intentionally have independent normals.
			var key := point.snapped(Vector3.ONE * 0.00001)
			if shared.has(key):
				max_seam = maxf(max_seam, normals[i].distance_to(shared[key]))
			shared[key] = normals[i]
			if point.y > shoulder_y + 0.070 and absf(point.x) > shoulder_x * 0.88:
				left = left or point.x < 0.0
				right = right or point.x > 0.0
		if not left or not right or shared.size() < 65:
			return _fail("The collar slopes to a cone instead of rounding over both sleeves")
	if max_seam > 0.002:
		return _fail("An upper shirt ring still splits the lighting into horizontal bands")
	print("GSA_OTA_ROUNDED_SHOULDERS_PASS")
	return true


func _verify_waist_cloth(sample: Array[StreetHuman]) -> bool:
	var rigid_error := 0.0
	for model in sample:
		var torso: MeshInstance3D = model._body.get_node("StreetTorso")
		var rig := model._waist_rig
		if torso.get_node_or_null(torso.skeleton) != rig or torso.get_skin_reference() == null:
			return _fail("Jacket was not skinned at the waist")
		var arrays := torso.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var hem := {}
		var intermediate := {}
		var coat := model.outfit_id == "work jacket"
		var commuter := model.outfit_id == "crossbody commuter"
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var hem_y := 0.805 if coat else 0.891
		for i in points.size():
			var influence := weights[i * 4 + 1]
			# Draped rims are not horizontal rings. Use their unchanged
			# atlas rows to require all twelve fully pelvis-weighted rim points.
			var on_hem := is_equal_approx(uv[i].y, 1.0) if commuter or model.surveyor else is_equal_approx(points[i].y, hem_y)
			# The sculpt may shift Y, but the same original transition
			# rings must still carry the same authored waist weights.
			var bind_y := lerpf(1.480, 0.891, uv[i].y) if model.surveyor else points[i].y
			if on_hem and influence > 0.999:
				if Vector2(points[i].x, points[i].z - 0.012).length() > 0.03:
					hem[points[i].snapped(Vector3.ONE * 0.00001)] = true
			elif influence > 0.01 and influence < 0.99:
				intermediate[snappedf(bind_y, 0.001)] = influence
			elif points[i].y >= 1.160 and influence > 0.001:
				return _fail("Waist weight reached the chest")
		if hem.size() != 12 or (model.outfit_id != "quilted vest" and intermediate.size() != 3):
			return _fail("Jacket hem lacked a full pelvis ring and three soft transition rings")
		var authored := {0.888: 0.86, 0.957: 0.48, 1.035: 0.12} if coat else {0.932: 0.86, 0.975: 0.48, 1.035: 0.12}
		for y: float in authored:
			# Mesh bone weights are quantized to 16 bits.
			if absf(intermediate.get(snappedf(y, 0.001), -1.0) - authored[y]) > 0.000020:
				return _fail("Jacket lost an authored waist transition weight")
		for pose in 5:
			match pose:
				0:
					model.stride(0.0, 0.0, 0.0)
					model.rest(1.2, 1.0)
				1:
					model.walk(0.19, 1.0)
				2:
					model.jog(0.23, 1.0)
				3:
					model.seated_at_wheel(0.7, Vector3(-0.18, 1.29, -0.39), Vector3(0.18, 1.29, -0.39))
				4:
					model.jog(0.16 + model.face_id * 0.14, 1.0)
			var skin_transform := rig.get_bone_global_pose(1) * torso.skin.get_bind_pose(1)
			for point: Vector3 in hem:
				var intended := model._leg_rig.to_global(point)
				var attached := torso.to_global(skin_transform * point)
				if attached.distance_to(intended) > 0.001:
					return _fail("Jacket hem slid away from the pelvis in pose " + str(pose))
				rigid_error = maxf(rigid_error, torso.to_global(point).distance_to(intended))
			if not _verify_waist_layers(model, torso, skin_transform, pose == 3):
				return false
		model.stride(0.0, 0.0, 0.0)
	if rigid_error < 0.009:
		return _fail("Waist regression did not exercise visible torso/hip separation")
	print("Waist rigid control would slide %.3f m" % rigid_error)
	print("GSA_OTA_FITTED_WAIST_PASS")
	return true


# Sample the upper trouser vertices where cloth layers should cover one
# another. The seated thighs legitimately project past the bottom hem.
func _verify_waist_layers(model: StreetHuman, torso: MeshInstance3D, pelvis_pose: Transform3D,
		seated: bool) -> bool:
	var reference := model._leg_rig
	var arrays := torso.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var skin_points := PackedVector3Array()
	var jacket_to_hip := reference.transform.affine_inverse() * model._body.transform
	for i in points.size():
		var vertex := points[i]
		skin_points.append(jacket_to_hip * vertex.lerp(pelvis_pose * vertex, weights[i * 4 + 1]))
	var garments: Array[MeshInstance3D] = [reference.get_node("StreetWaist")]
	if not seated:
		for hip in model._hips:
			garments.append(hip.get_node("TrouserCloth"))
	for garment in garments:
		var to_hip := reference.global_transform.affine_inverse() * garment.global_transform
		for vertex: Vector3 in garment.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			# Knee-weighted vertices cannot reach the waist in these poses.
			if garment.name == "TrouserCloth" and vertex.y < -0.26:
				continue
			var point := to_hip * vertex
			var layer_minimum := 0.826 if model.outfit_id == "work jacket" else 0.916
			if model.outfit_id == "crossbody commuter" and point.z > 0.045 and absf(point.x) < 0.081:
				layer_minimum = 0.876
			if point.y < layer_minimum or point.y > 1.0:
				continue
			var origin := Vector3(0.0, point.y, 0.0)
			var distance := origin.distance_to(point)
			if distance < 0.001:
				continue
			var ray := (point - origin) / distance
			var edge := 0.0
			for k in range(0, indices.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(origin, ray,
					skin_points[indices[k]], skin_points[indices[k + 1]], skin_points[indices[k + 2]])
				if hit != null:
					edge = maxf(edge, origin.distance_to(hit))
			if distance - edge > 0.001:
				return _fail("Trousers broke through the jacket above the hem: %s, %s, seated %s, %.3f m" %
					[model.outfit_id, garment.name, seated, distance - edge])
	return true


func _verify_head_silhouette(model: StreetHuman) -> bool:
	var crown := model._head_pivot.get_node_or_null("Headwear") as Node3D
	if crown == null:
		return _fail("Missing individual head silhouettes")
	var low := Vector3.INF
	var high := -Vector3.INF
	var summit := Vector3.ZERO
	for part: MeshInstance3D in crown.find_children("*", "MeshInstance3D", true, false):
		for point in part.mesh.get_faces():
			var local := crown.to_local(part.to_global(point))
			low = low.min(local)
			high = high.max(local)
			if local.y > summit.y:
				summit = local
	var shaped := false
	match model.face_id:
		0: shaped = low.z < -0.16 and high.y > 0.22 and _verify_field_cap(crown)
		1:
			var hair := crown.get_node_or_null("HairShell") as MeshInstance3D
			if hair == null:
				return _fail("Older resident is missing the single swept crown")
			var silver := (hair.material_override as StandardMaterial3D).albedo_color
			var points: PackedVector3Array = hair.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var front_temple := INF
			for point: Vector3 in points:
				if point.x > 0.044 and point.x < 0.067 and point.z < -0.047:
					front_temple = minf(front_temple, point.y)
			var center_nape := INF
			var side_nape := INF
			for point: Vector3 in points:
				if absf(point.x) < 0.017 and point.z > 0.070:
					center_nape = minf(center_nape, point.y)
				elif absf(point.x) > 0.058 and point.z > 0.035 and point.z < 0.063:
					side_nape = minf(side_nape, point.y)
			var hair_image := (hair.material_override as StandardMaterial3D).albedo_texture.get_image()
			var roots := hair_image.get_pixel(16, 1).get_luminance()
			var sweep := hair_image.get_pixel(16, 17).get_luminance()
			if not is_finite(center_nape) or not is_finite(side_nape) or side_nape - center_nape < 0.019 \
					or roots >= sweep - 0.095:
				return _fail("Swept silver hair needs the lower tapered nape and darker roots.")
			print("GSA_OTA_SILVER_NAPE_TAPER_PASS")
			var swept_side := -INF
			var opposite_side := -INF
			for point: Vector3 in points:
				if point.x < -0.050:
					swept_side = maxf(swept_side, point.y)
				elif point.x > 0.025:
					opposite_side = maxf(opposite_side, point.y)
			shaped = summit.x < -0.012 and high.y >= 0.242 and high.y < 0.253 and \
				swept_side - opposite_side > 0.015 and silver.get_luminance() > 0.42 and \
				front_temple > 0.141 and front_temple < 0.171
			if shaped:
				print("GSA_OTA_SILVER_SIDE_SWEEP_PASS %.1f mm" % (1000.0 * (swept_side - opposite_side)))
			print("Older resident crown: %.1f mm temple, %.1f mm height, %.2f luminance" % \
				[front_temple * 1000.0, high.y * 1000.0, silver.get_luminance()])
		2:
			# Curly hair retains breadth, but its tip stays closer to the scalp
			# than the former tall, vertical-sided mass.
			print("Commuter crown: %.1f mm high, %.1f mm wide" % [high.y * 1000.0, (high.x - low.x) * 1000.0])
			shaped = high.x - low.x > 0.165 and high.y > 0.243 and high.y < 0.256 and \
				model._head_pivot.has_node("GlassesTempleLeft") and model._head_pivot.has_node("GlassesTempleRight")
		3: shaped = low.z > -0.107 and high.y > 0.237 and high.y < 0.244 and _verify_dock_knit_cap(crown)
		4: shaped = high.y < 0.228 and low.z > -0.096
		5:
			shaped = high.z > 0.15 and low.y < -0.08
			var gathered := crown.get_node_or_null("HairShell") as MeshInstance3D
			if gathered == null:
				return _fail("The ponytail needs the original fitted hair shell.")
			var crown_back := -INF
			for point in gathered.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if point.y > 0.165 and point.y < 0.235:
					crown_back = maxf(crown_back, point.z)
			if crown_back < 0.102 or crown_back > 0.108:
				return _fail("Ponytail crown needs a gentle sweep toward its existing tie.")
			print("GSA_OTA_PONY_CROWN_GATHER_PASS")
	return shaped or _fail("Head silhouette did not match its shape: " + model.headwear_id)


func _verify_dock_knit_cap(crown: Node3D) -> bool:
	var cap := crown.get_node_or_null("FoldedKnitCap") as MeshInstance3D
	if cap == null or crown.get_child_count() != 1 or cap.mesh.get_surface_count() != 1 or cap.mesh.get_faces().size() != 648:
		return _fail("The dock worker's folded knit cap must be one 216-triangle shell")
	var arrays := cap.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var front := INF
	var back := INF
	var seam := INF
	var knit := -INF
	var cuff := -INF
	for i in points.size():
		var v := points[i]
		if v.z < -0.084:
			front = minf(front, v.y)
		elif v.z > 0.085:
			back = minf(back, v.y)
		if v.y > 0.156 and v.y < 0.169:
			seam = minf(seam, colors[i].get_luminance())
		if v.y > 0.137 and v.y < 0.153:
			cuff = maxf(cuff, colors[i].get_luminance())
		if v.y > 0.212:
			knit = maxf(knit, colors[i].get_luminance())
	if front - back < 0.009 or front - back > 0.014 or knit - seam < 0.085:
		return _fail("The cuff lost its shaped brim or darker fold")
	var face := crown.get_parent().get_node_or_null("FaceSkin") as MeshInstance3D
	if face == null:
		return _fail("Dock cap fit requires the authored head shell.")
	var skin_faces := face.mesh.get_faces()
	var cap_faces := cap.mesh.get_faces()
	var clearance := INF
	var sampled := 0
	for point in skin_faces:
		if point.y < 0.166:
			continue
		var origin := Vector3(0.0, point.y, 0.0)
		var delta := point - origin
		var reach := -INF
		var direction := delta.normalized()
		for i in range(0, cap_faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction,
				cap_faces[i], cap_faces[i + 1], cap_faces[i + 2])
			if hit is Vector3:
				reach = maxf(reach, origin.distance_to(hit))
		clearance = minf(clearance, reach - delta.length())
		sampled += 1
	if sampled < 250 or clearance < 0.008:
		return _fail("Dock watch cap must cover the upper scalp with 8 mm clearance.")
	if cuff - knit < 0.125 or cuff - seam < 0.23:
		return _fail("The lighter folded cuff must read above the dark yarn fold.")
	print("GSA_OTA_DOCK_KNIT_CUFF_PASS")
	print("GSA_OTA_DOCK_KNIT_CAP_PASS")
	return true


func _verify_field_cap(crown: Node3D) -> bool:
	var cap := crown.get_node_or_null("PanelFieldCap") as MeshInstance3D
	if cap == null or crown.get_child_count() != 1 or cap.mesh.get_surface_count() != 1:
		return _fail("Surveyor needs one fitted cap with a separate visor silhouette")
	var faces := cap.mesh.get_faces()
	if faces.size() > 192 * 3:
		return _fail("Shaped field cap exceeded the two stock pieces' triangle budget")
	var visor_center := -INF
	var visor_side := -INF
	var visor_reach := INF
	var visor_tip := INF
	var adjuster_width := 0.0
	for vertex in faces:
		if absf(vertex.x) < 0.004 and vertex.z < -0.175:
			visor_center = maxf(visor_center, vertex.y)
			visor_reach = minf(visor_reach, vertex.z)
		if absf(vertex.x) > 0.074 and vertex.z < -0.11:
			visor_side = maxf(visor_side, vertex.y)
			visor_tip = minf(visor_tip, vertex.z)
		if vertex.z > 0.087 and vertex.y < 0.155:
			adjuster_width = maxf(adjuster_width, absf(vertex.x) * 2.0)
	var array := cap.mesh.surface_get_arrays(0)
	var paints: PackedColorArray = array[Mesh.ARRAY_COLOR]
	var palette := {}
	for shade in paints:
		palette[shade] = true
	if not is_finite(visor_side) or not is_finite(visor_center) or \
			visor_center - visor_side < 0.017 or visor_tip - visor_reach < 0.055 or \
			adjuster_width < 0.070 or palette.size() < 6:
		return _fail("Surveyor cap lost its curved bill, fitted back strap or cloth panel tones")
	print("GSA_OTA_PANEL_FIELD_CAP_PASS %.1f mm bill crown, %d triangles, one surface" %
		[(visor_center - visor_side) * 1000.0, faces.size() / 3])
	return true


func _verify_hair_paint(model: StreetHuman) -> bool:
	var shell := model._head_pivot.get_node_or_null("Headwear/HairShell") as MeshInstance3D
	if model.face_id in [0, 3]:
		return shell == null or _fail("Hair paint replaced the survey cap or beanie")
	if shell == null or shell.mesh.get_surface_count() != 1:
		return _fail("Hair paint must stay on the existing shell surface")
	var style := model.face_id if model.face_id < 3 else model.face_id - 1
	var material := shell.material_override as StandardMaterial3D
	var pattern := StreetHuman._hair_map(style)
	if material.albedo_texture != pattern or material.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		return _fail("Hair shell lost its cached mipmapped directional paint")
	var image := pattern.get_image()
	if image.get_size() != Vector2i(64, 32) or not image.has_mipmaps():
		return _fail("Hair paint exceeded its tile budget or lost its mip chain")
	var low := 1.0
	var high := 0.0
	for x in image.get_width():
		var value := image.get_pixel(x, 10).r
		low = minf(low, value)
		high = maxf(high, value)
		if absf(image.get_pixel(x, 31).r - image.get_pixel(0, 31).r) > 0.001:
			return _fail("Hair paint pinched at the crown tip")
	if high - low < 0.075 or high - low > 0.38:
		return _fail("Hair paint is flat or too contrasty for the street camera")
	var arrays := shell.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var first_side := PackedVector3Array()
	var last_side := PackedVector3Array()
	for j in uv.size():
		if is_zero_approx(uv[j].x):
			first_side.append(points[j])
		if is_equal_approx(uv[j].x, 1.0):
			last_side.append(points[j])
	for point in first_side:
		if not last_side.has(point):
			return _fail("Hair texture seam opened a gap in the shell")
	if first_side.size() < 4 or last_side.size() != first_side.size():
		return _fail("Hair UVs did not split at the wraparound seam")
	for j in range(0, indices.size(), 3):
		var u := Vector3(uv[indices[j]].x, uv[indices[j + 1]].x, uv[indices[j + 2]].x)
		if maxf(u.x, maxf(u.y, u.z)) - minf(u.x, minf(u.y, u.z)) > 0.08:
			return _fail("Hair UVs smear a triangle across the wraparound seam")
	if model.face_id == 2 and not _verify_curl_fringe(points, uv):
		return false
	if model.face_id == 4 and not _verify_close_crop(model, shell):
		return false
	return true


func _verify_curl_fringe(points: PackedVector3Array, uv: PackedVector2Array) -> bool:
	# Trace the outer edge of the wrapped lower row, not the inward-facing
	# return strip. Either side of the forehead must dip into a lock.
	var samples := PackedFloat32Array([-INF, -INF, -INF])
	var angles := [16.0 / 24.0, 18.0 / 24.0, 20.0 / 24.0]
	for i in uv.size():
		if not is_equal_approx(uv[i].y, 0.5 / 32.0):
			continue
		for j in samples.size():
			if is_equal_approx(uv[i].x, angles[j]):
				samples[j] = maxf(samples[j], points[i].y)
	if not is_finite(samples[0]) or not is_finite(samples[1]) or not is_finite(samples[2]):
		return _fail("Missing commuter fringe edge samples")
	var left := samples[1] - samples[0]
	var right := samples[1] - samples[2]
	print("Commuter fringe: %.1f / %.1f mm below the central hairline" % [left * 1000.0, right * 1000.0])
	return (left >= 0.016 and right >= 0.016) or _fail("Commuter fringe reads as one flat cap edge")


func _verify_close_crop(model: StreetHuman, shell: MeshInstance3D) -> bool:
	var face := model._head_pivot.get_node("FaceSkin") as MeshInstance3D
	var bare := face.mesh.get_faces()
	var covered := shell.mesh.get_faces()
	var min_clearance := INF
	var max_clearance := -INF
	for y: float in [0.148, 0.157, 0.169, 0.180, 0.191, 0.201, 0.208, 0.213]:
		for step in 72:
			var angle := TAU * (step + 0.25) / 72.0
			var direction := Vector3(cos(angle), 0, sin(angle))
			var from := Vector3(0, y, 0.013) + 0.25 * direction
			var skin_distance := _radial_distance(from, -direction, bare)
			var hair_distance := _radial_distance(from, -direction, covered)
			if is_inf(skin_distance) or is_inf(hair_distance):
				return _fail("Close crop left a hole in the covered scalp")
			var separation := skin_distance - hair_distance
			min_clearance = minf(min_clearance, separation)
			max_clearance = maxf(max_clearance, separation)
	print("GSA_OTA_CLOSE_CROP_CLEARANCE ", 1000.0 * min_clearance, " to ", 1000.0 * max_clearance, " mm")
	return (min_clearance > 0.0003 and max_clearance < 0.011) or _fail("Close crop cut into the scalp or stood too far above it")


func _radial_distance(origin: Vector3, direction: Vector3, triangles: PackedVector3Array) -> float:
	var nearest := INF
	for i in range(0, triangles.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction, triangles[i], triangles[i + 1], triangles[i + 2])
		if hit is Vector3:
			nearest = minf(nearest, origin.distance_to(hit))
	return nearest


func _verify_cast_blinks(sample: Array[StreetHuman]) -> bool:
	var start_times := {}
	for model in sample:
		var start: float = StreetHuman.FIRST_BLINK[model.face_id]
		start_times[start] = true
		if model._eye_marks.size() != 4 or model._closed_lids.size() != 2 or \
				not is_equal_approx(model._blink_at(start + 0.074), 1.0) or \
				model._blink_at(start + 0.033) < 0.35 or model._blink_at(start + 0.033) > 0.65 or \
				not is_zero_approx(model._blink_at(start + 0.205)):
			return _fail("Blink did not close quickly, then fully reopen")
		var head_basis := model._head_pivot.basis
		model._pose_eyelids(0.5)
		for mark in model._eye_marks:
			if not mark.visible or mark.scale.y > 0.6 or mark.scale.y < 0.5:
				return _fail("The half-closed blink jumped directly to a hidden eye")
			if not _paint_stays_on_face(model, mark):
				return false
		model._pose_eyelids(1.0)
		for mark in model._eye_marks:
			if mark.visible:
				return _fail("A closed eyelid left visible eye whites")
		for lid in model._closed_lids:
			if not lid.visible:
				return _fail("A closed eyelid was missing its narrow crease")
		model._pose_eyelids(0.0)
		if not model._head_pivot.basis.is_equal_approx(head_basis):
			return _fail("Blink incorrectly changed the head direction")
		for mark in model._eye_marks:
			if not mark.visible or not mark.scale.is_equal_approx(Vector3.ONE):
				return _fail("An eye did not fully reopen")
		if not _verify_eye_paint(model):
			return false
	if start_times.size() != sample.size():
		return _fail("The cast blinked in sync")
	print("GSA_OTA_STAGGERED_BLINKS_PASS")
	print("GSA_OTA_TAPERED_EYE_CONTOURS_PASS")
	return true


func _verify_eye_paint(model: StreetHuman) -> bool:
	if model._irises.size() != 2:
		return _fail("The character is missing independent iris paint")
	var neutral: Array[Mesh] = [model._irises[0].mesh, model._irises[1].mesh]
	for side in 2:
		if not _iris_inside_aperture(model, side):
			return false
	for direction: float in [-1.0, 1.0]:
		for step in range(1, StreetHuman.EYE_STEPS + 1):
			var fraction := float(step) / StreetHuman.EYE_STEPS
			model.look_sideways(0.0, StreetHuman.EYE_YAW_LIMIT * direction * fraction)
			for i in 2:
				var iris: MeshInstance3D = model._irises[i]
				var shift := iris.mesh.get_aabb().get_center().x - neutral[i].get_aabb().get_center().x
				if absf(shift + direction * StreetHuman.IRIS_TRAVEL * fraction) > 0.0001:
					return _fail("The irises did not track together within the eyes")
				if not _paint_stays_on_face(model, iris) or not _iris_inside_aperture(model, i):
					return false
			model._pose_eyelids(0.55)
			for iris in model._irises:
				if not iris.visible or not _paint_stays_on_face(model, iris):
					return false
			model._pose_eyelids(1.0)
			if model._irises[0].visible or model._irises[1].visible:
				return _fail("The glancing irises showed through closed lids")
			model._pose_eyelids(0.0)
	model.look_sideways(0.0)
	if model._irises[0].mesh != neutral[0] or model._irises[1].mesh != neutral[1]:
		return _fail("Released gaze did not restore the original iris paint")
	return true


func _iris_inside_aperture(model: StreetHuman, side: int) -> bool:
	var lid: MeshInstance3D = model._head_pivot.get_node_or_null("LeftLidContour" if side == 0 else "RightLidContour")
	if lid == null or lid.mesh.get_surface_count() != 1:
		return _fail("Missing the single tapered eye aperture")
	var rows := lid.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = rows[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	# The central ribbon uses two sclera pigments, not an arbitrary
	# minimum brightness. The fitted dock lid has a different upper shade.
	var lower := model.skin.lerp(Color("#e4d4b8"), 0.44)
	var upper := model.skin.lerp(Color("#e4d4b8"), 0.53)
	if model.face_id == 3:
		lower = model.skin.lerp(Color("#e7d9c4"), 0.66)
		upper = model.skin.lerp(Color("#d4c1ac"), 0.50)
	var whites := PackedVector2Array()
	for i in range(0, indices.size(), 3):
		var is_sclera := true
		for j in 3:
			var color := colors[indices[i + j]]
			if not _eye_pigment_matches(color, lower) and not _eye_pigment_matches(color, upper):
				is_sclera = false
				break
		if not is_sclera:
			continue
		for j in 3:
			var p := points[indices[i + j]]
			whites.append(Vector2(p.x, p.y))
	if whites.size() != 30:
		return _fail("The tapered aperture is missing either point or continuous sclera")
	var facets := lid.mesh.get_faces()
	var pupil := model._irises[side].mesh.get_faces()
	var samples := PackedVector3Array(pupil)
	for i in range(0, pupil.size(), 3):
		samples.append((pupil[i] + pupil[i + 1] + pupil[i + 2]) / 3.0)
	for vertex in samples:
		var inside := false
		for i in range(0, whites.size(), 3):
			if _triangle_contains(Vector2(vertex.x, vertex.y), whites[i], whites[i + 1], whites[i + 2]):
				inside = true
				break
		if not inside:
			return _fail("The iris painted over the lid when looking sideways")
		var rim_depth := _facial_depth(facets, vertex.x, vertex.y)
		if rim_depth == 0.0 or rim_depth - vertex.z < 0.00025 or rim_depth - vertex.z > 0.00055:
			return _fail("An iris facet intersected the painted eye opening")
	return true


# ArrayMesh stores vertex color with 8-bit channel quantization.
func _eye_pigment_matches(color: Color, expected: Color) -> bool:
	const QUANTIZATION := 1.0 / 255.0 + 0.000001
	return maxf(maxf(absf(color.r - expected.r), absf(color.g - expected.g)),
		maxf(absf(color.b - expected.b), absf(color.a - expected.a))) <= QUANTIZATION


func _triangle_contains(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var ab := (b - a).cross(p - a)
	var bc := (c - b).cross(p - b)
	var ca := (a - c).cross(p - c)
	return minf(ab, minf(bc, ca)) >= -1.0e-9 or maxf(ab, maxf(bc, ca)) <= 1.0e-9


func _paint_stays_on_face(model: StreetHuman, mark: MeshInstance3D) -> bool:
	var skin_mesh: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
	var triangles := skin_mesh.mesh.get_faces()
	for original: Vector3 in mark.mesh.get_faces():
		var vertex := mark.transform * original
		var touches := false
		for i in range(0, triangles.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(vertex - Vector3.BACK * 0.0005,
				Vector3.BACK, triangles[i], triangles[i + 1], triangles[i + 2])
			if hit != null and absf(vertex.z - hit.z) <= 0.003:
				touches = true
				break
		if not touches:
			return _fail("Blink lifted an eye detail off the face")
	return true


func _verify_neckline(sample: Array[StreetHuman]) -> bool:
	var largest := 0.0
	for model in sample:
		var mesh: MeshInstance3D = model._body.get_node_or_null("StreetNeck")
		var collar: MeshInstance3D = model._body.get_node_or_null("StreetCollar")
		var rig := model._neck_rig
		if mesh == null or collar == null or rig == null or mesh.skin.get_bind_count() != 2:
			return _fail("The collar and head are not joined by a tapered flexible neck")
		var neck := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = neck[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = neck[Mesh.ARRAY_WEIGHTS]
		var neck_normals: PackedVector3Array = neck[Mesh.ARRAY_NORMAL]
		var face: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
		var head_arrays := face.mesh.surface_get_arrays(0)
		var head_vertices: PackedVector3Array = head_arrays[Mesh.ARRAY_VERTEX]
		var head_normals: PackedVector3Array = head_arrays[Mesh.ARRAY_NORMAL]
		var jaw_tip := INF
		var throat := INF
		var throat_width := 0.0
		for v in head_vertices:
			if absf(v.y + 0.016) < 0.0001:
				jaw_tip = minf(jaw_tip, v.z)
			if v.y < -0.017:
				throat = minf(throat, v.z)
				throat_width = maxf(throat_width, absf(v.x))
		if throat - jaw_tip < 0.020 or throat_width < 0.032:
			return _fail("The throat is too far forward under the chin or pinches at the sides: profile %s, setback %.3f m, half-width %.3f m" % [model.face_id, throat - jaw_tip, throat_width])
		var collar_pose := collar.transform
		var bounds := collar.mesh.get_aabb()
		var intermediate := 0
		for yaw: float in [-0.55, 0.55]:
			model.look_sideways(yaw)
			model._head_pivot.rotation.x = 0.065 if yaw > 0.0 else -0.065
			model._fit_neck()
			if not collar.transform.is_equal_approx(collar_pose):
				return _fail("The collar was pulled off the shoulders")
			var head_local := model._head_pivot.transform.affine_inverse()
			var head_normal_basis := head_local.basis.transposed()
			var rim_count := 0
			var head_rigid := Transform3D(model._head_pivot.basis.orthonormalized(), model._head_pivot.position)
			var pivot := model._head_pivot.position
			var pose := rig.get_bone_global_pose(1) * mesh.skin.get_bind_pose(1)
			for i in vertices.size():
				var v := vertices[i]
				var w := weights[i * 4 + 1]
				var result := v.lerp(pose * v, w)
				if v.y <= bounds.end.y and v.distance_to(result) > 0.0001:
					return _fail("The neck pulled out of the collar")
				if w > 0.02 and w < 0.98:
					intermediate += 1
				if w > 0.98:
					if not result.is_equal_approx(head_rigid * (v - pivot)):
						return _fail("The upper neck slipped instead of turning with the head")
					var joined := head_local * result
					var matched := false
					for j in head_vertices.size():
						if joined.distance_to(head_vertices[j]) > 0.00002:
							continue
						var neck_normal := (pose.basis * neck_normals[i]).normalized()
						var head_normal := (head_normal_basis * head_normals[j]).normalized()
						if neck_normal.dot(head_normal) > 0.99999:
							matched = true
							break
					if not matched:
						return _fail("A turning face and neck must share every rim point and normal")
					rim_count += 1
					largest = maxf(largest, result.distance_to(v))
			if rim_count != 24:
				return _fail("The head and neck did not meet along one closed 24-point rim")
		if intermediate < 50:
			return _fail("No blend between neck base and head")
		model.look_sideways(0.0)
		model._head_pivot.rotation.x = 0.0
		model._fit_neck()
	if largest < 0.023:
		return _fail("The upper neck did not deform with head movement")
	print("Neck upper rim moved %.3f m with the head while the collar stayed anchored." % largest)
	print("GSA_OTA_MATCHED_HEAD_NECK_RIM_PASS")
	print("GSA_OTA_FITTED_NECKLINE_PASS")
	return true


func _verify_shaped_ears(sample: Array[StreetHuman]) -> bool:
	var profiles := {}
	for model in sample:
		var part := model._head_pivot.get_node_or_null("EarShellPair") as MeshInstance3D
		var face := model._head_pivot.get_node_or_null("FaceSkin") as MeshInstance3D
		if part == null or part.mesh.get_surface_count() != 1 or face == null or \
				part.material_override != face.material_override or part.material_override.next_pass != null:
			return _fail("The pair should share one original skin surface without an extra pass")
		var shells := part.mesh.get_faces()
		for side in [-1.0, 1.0]:
			var triangles := PackedVector3Array()
			for i in range(0, shells.size(), 3):
				var left := shells[i].x < 0.0
				if (shells[i + 1].x < 0.0) != left or (shells[i + 2].x < 0.0) != left:
					return _fail("An ear shell triangle crossed the head center")
				if (side < 0.0) == left:
					triangles.append_array(shells.slice(i, i + 3))
			if triangles.is_empty() or triangles.size() * 2 != shells.size():
				return _fail("Both complete shaped ears must remain in the batch")
			var outline := AABB(triangles[0], Vector3.ZERO)
			for point in triangles:
				outline = outline.expand(point)
			var reach: float = outline.end.x if side > 0 else -outline.position.x
			if outline.size.y < 0.047 or outline.size.y > 0.060 or reach < 0.086 or reach > 0.092:
				return _fail("The cast lost the tapered ear outline")
			profiles[snappedf(outline.size.y, 0.0005)] = true
			var edges := {}
			var inner := 0.0
			var outward_normal := 0.0
			for i in range(0, triangles.size(), 3):
				var a := triangles[i]
				var b := triangles[i + 1]
				var c := triangles[i + 2]
				var edge_normal := (c - a).cross(b - a)
				if edge_normal.length_squared() < 1.0e-15:
					return _fail("The shaped ear has a degenerate fold")
				if side * (a.x + b.x + c.x) / 3.0 > 0.071:
					outward_normal += edge_normal.x * side
				for k in 3:
					var p := triangles[i + k]
					var q := triangles[i + (k + 1) % 3]
					var key := [p, q]
					edges[key] = int(edges.get(key, 0)) + 1
					if absf(p.y - 0.063) < 0.0001 and absf(p.z + 0.004) < 0.0001:
						inner = side * p.x
			if outward_normal <= 0.0004 or inner < 0.073 or reach - inner < 0.011:
				return _fail("The ear is hollow outside, flat, or inverted")
			for key: Array in edges:
				if edges[key] != 1 or edges.get([key[1], key[0]], 0) != 1:
					return _fail("The ear was not one closed connected surface")
			if model.face_id == 2:
				if not _glasses_arm_clears_head(model, side):
					return false
				# Verify the end of the temple lands inside the shaped ear.
				var temple_end := Vector3(side * 0.077, 0.081, 0.008)
				var before := 0
				var after := 0
				var origin := Vector3(0.0, temple_end.y, temple_end.z)
				for i in range(0, triangles.size(), 3):
					var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.RIGHT * side,
						triangles[i], triangles[i + 1], triangles[i + 2])
					if hit == null:
						continue
					if side * hit.x < side * temple_end.x:
						before += 1
					else:
						after += 1
				if before == 0 or after == 0:
					return _fail("A glasses temple no longer reaches the ear")
	if profiles.size() < 5:
		return _fail("The ears reused the same outlines across the cast")
	print("GSA_OTA_SCULPTED_EAR_SHELLS_PASS")
	print("GSA_OTA_BATCHED_EAR_SHELLS_PASS")
	return true


func _glasses_arm_clears_head(model: StreetHuman, side: float) -> bool:
	var head := model._head_pivot
	var temple: Node3D = head.get_node("GlassesTempleLeft" if side < 0.0 else "GlassesTempleRight")
	var part := temple as MeshInstance3D
	if part == null:
		for child in temple.get_children():
			if child is MeshInstance3D:
				part = child
				break
	if part == null:
		return _fail("The glasses temple is missing from the head")
	var outline := PackedVector3Array()
	for p: Vector3 in part.mesh.get_faces():
		outline.append(head.to_local(part.to_global(p)))
	var skin: MeshInstance3D = head.get_node("FaceSkin")
	var skin_facets := skin.mesh.get_faces()
	var min_clearance := INF
	for i in 35:
		var z := -0.078 + float(i) * 0.002
		var outer := Vector3.ZERO
		for j in range(0, outline.size(), 3):
			for k in 3:
				var a := outline[j + k]
				var b := outline[j + (k + 1) % 3]
				if (a.z < z) == (b.z < z):
					continue
				var p := a.lerp(b, inverse_lerp(a.z, b.z, z))
				if side * p.x > side * outer.x:
					outer = p
		if outer.is_zero_approx():
			return _fail("The glasses arm has a break between frame and ear")
		var origin := Vector3(side * 0.25, outer.y, z)
		for j in range(0, skin_facets.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(origin, -side * Vector3.RIGHT,
				skin_facets[j], skin_facets[j + 1], skin_facets[j + 2])
			if hit != null:
				min_clearance = minf(min_clearance, side * (outer.x - hit.x))
	if min_clearance < 0.0015 or min_clearance == INF:
		return _fail("A glasses arm entered the face: %.3f mm outer clearance" % (min_clearance * 1000.0))
	print("Glasses arm kept %.2f mm minimum outer clearance across 35 sections." % (min_clearance * 1000.0))
	return true


func _verify_lip_contours(sample: Array[StreetHuman]) -> bool:
	var widths := {}
	var corner_heights := {}
	for model in sample:
		var lips: MeshInstance3D = model._head_pivot.get_node_or_null("LipContour")
		var skin_mesh: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
		if lips == null or lips.mesh.get_surface_count() != 1:
			return _fail("Lips are missing continuous upper and lower contour paint")
		var bounds := lips.mesh.get_aabb()
		if bounds.size.x < 0.029 or bounds.size.x > (0.045 if model.face_id == 0 else 0.043) or bounds.size.y < 0.006 or bounds.size.y > 0.014:
			return _fail("A lip contour lost its natural local size")
		widths[snappedf(bounds.size.x, 0.001)] = true
		var dark := 1.0
		var light := 0.0
		var data := lips.mesh.surface_get_arrays(0)
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for color in colors:
			dark = minf(dark, color.get_luminance())
			light = maxf(light, color.get_luminance())
		if light - dark < 0.12:
			return _fail("The lips lost their shaded center crease")
		var skin_facets := skin_mesh.mesh.get_faces()
		var lip_facets := lips.mesh.get_faces()
		for i in range(0, lip_facets.size(), 3):
			var point := (lip_facets[i] + lip_facets[i + 1] + lip_facets[i + 2]) / 3.0
			var relief := _facial_depth(skin_facets, point.x, point.y) - point.z
			if relief <= 0.0001 or relief > 0.0030:
				return _fail("Lip paint clipped through or floated off the face")
			for j in 3:
				var p := lip_facets[i + j]
				if absf(p.x - bounds.position.x) < 0.0001:
					corner_heights[snappedf(p.y, 0.0005)] = true
	if widths.size() != sample.size() or corner_heights.size() < 5:
		return _fail("The cast lost distinct mouth widths and resting expressions")
	print("GSA_OTA_CONTOURED_LIPS_PASS")
	return true


func _verify_face_sculpt(sample: Array[StreetHuman]) -> bool:
	var nose_shapes := {}
	var jaw_shapes := {}
	for model in sample:
		var face: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
		var shell := face.mesh.get_faces()
		var tip := _facial_depth(shell, 0.001, 0.0585)
		var bridge := _facial_depth(shell, 0.001, 0.095)
		var cheek := _facial_depth(shell, 0.040, 0.0585)
		var socket := _facial_depth(shell, 0.040, 0.0860)
		if tip > -0.109 or bridge >= -0.086 or cheek - tip < 0.017 or socket - cheek < 0.004:
			return _fail("The continuous face shell lost its nose relief or cheek contour: %s %s" % [model.face_id, Vector4(tip, bridge, cheek, socket)])
		nose_shapes[snappedf(tip, 0.0002)] = true
		var jaw_width := 0.0
		for p in shell:
			if absf(p.y + 0.016) < 0.0001:
				jaw_width = maxf(jaw_width, absf(p.x))
		jaw_shapes[snappedf(jaw_width, 0.001)] = true
		# Face and flexible neck are two mesh resources but one skin shell.
		# The only open edges are the lower rim buried inside the collar.
		var whole := PackedVector3Array()
		var cast: Vector4 = StreetHuman.HEADS[model.face_id]
		var rest_scale := Vector3(cast.x, cast.y, 1.0)
		var neck: MeshInstance3D = model._body.get_node("StreetNeck")
		# Use the actual render vertices; get_faces() rounds physics triangles
		# before the face's cast scale is applied.
		for part in [face, neck]:
			var rows: Array = part.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
			for j in indices:
				var point := points[j]
				whole.append(model._head_pivot.position + point * rest_scale if part == face else point)
		var edges := {}
		var buried := {}
		for i in range(0, whole.size(), 3):
			for j in 3:
				var p := whole[i + j]
				var q := whole[i + (j + 1) % 3]
				var a := str(p.snapped(Vector3.ONE * 0.00001))
				var b := str(q.snapped(Vector3.ONE * 0.00001))
				var edge := a + "|" + b if a < b else b + "|" + a
				edges[edge] = int(edges.get(edge, 0)) + 1
				if is_equal_approx(p.y, 1.443) and is_equal_approx(q.y, 1.443):
					buried[edge] = true
		var holes := 0
		for edge in edges:
			if edges[edge] == 1 and buried.has(edge):
				holes += 1
			elif edges[edge] != 2:
				return _fail("Sculpted face and neck had an open or overlapping seam: %s, face %s, adjacency %s" % [edge, model.face_id, edges[edge]])
		if holes != 24:
			return _fail("Only the lower rim inside the collar should be open")
	if nose_shapes.size() != sample.size() or jaw_shapes.size() != sample.size():
		return _fail("The cast reused a nose or jaw shape")
	print("GSA_OTA_SCULPTED_FACE_SHELL_PASS")
	return true


func _facial_depth(triangles: PackedVector3Array, x: float, y: float) -> float:
	var z := 0.0
	var from := Vector3(x, y, -0.25)
	for i in range(0, triangles.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.BACK, triangles[i], triangles[i + 1], triangles[i + 2])
		if hit != null:
			z = minf(z, hit.z)
	return z


func _verify_brow_notice(model: StreetHuman) -> bool:
	var idle: Array[Mesh] = [model._brows[0].mesh, model._brows[1].mesh]
	var eye_limit := StreetHuman.EYE_YAW_LIMIT
	if model.surveyor:
		model.look_sideways(0.0, eye_limit, 1.0)
		var stayed := model._brows[0].mesh == idle[0] and model._brows[1].mesh == idle[1]
		model.look_sideways(0.0)
		return stayed or _fail("Walking surveyor inherited a pedestrian-only expression")
	for side in 2:
		var direction := 1.0 if side == 0 else -1.0
		model.look_sideways(0.0, direction * eye_limit, 1.0)
		var raised := model._brows[side].mesh
		var motion := raised.get_aabb().position.y - idle[side].get_aabb().position.y
		var lesser := model._brows[1 - side].mesh.get_aabb().position.y - idle[1 - side].get_aabb().position.y
		if motion < 0.0035 or motion > 0.0061 or lesser >= motion * 0.60 or 				raised.get_faces().size() != idle[side].get_faces().size() or not _verify_face_paint(model):
			return _fail("Noticing should briefly lift the nearer brow without detaching the paint")
		model.look_sideways(0.0, direction * eye_limit, 1.0)
		if raised != model._brows[side].mesh:
			return _fail("A held expression rebuilt its brow instead of reusing the cached pose")
	model.look_sideways(0.0)
	return (model._brows[0].mesh == idle[0] and model._brows[1].mesh == idle[1]) or _fail("The brow did not relax")


func _verify_field_hairline(model: StreetHuman) -> bool:
	var surface := model._head_pivot.get_node("FaceSkin") as MeshInstance3D
	var nape := model._head_pivot.get_node_or_null("FieldNape") as MeshInstance3D
	if nape == null or nape.mesh.get_surface_count() != 1:
		return _fail("The field cap needs one fitted short-hair nape strip")
	var profile: Vector4 = StreetHuman.HEADS[0]
	var control := StreetHuman.Face.mesh(profile.z, profile.w, 0, model.skin)
	var old := control.surface_get_arrays(0)
	var current := surface.mesh.surface_get_arrays(0)
	if surface.mesh.get_faces() != control.get_faces() or current[Mesh.ARRAY_COLOR] != old[Mesh.ARRAY_COLOR]:
		return _fail("The under-cap hairline must not move or repaint the original face")
	var arrays := nape.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var head := surface.mesh.get_faces()
	var ink := 0
	for i in positions.size():
		var point := positions[i]
		if point.y < 0.065 or point.y > 0.155 or point.z < -0.003 or point.z > 0.090:
			return _fail("Short hair escaped the space behind the face and under the cap")
		var outward := Vector3(point.x, 0.0, point.z - 0.005).normalized()
		var gap := INF
		for face in range(0, head.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(point + outward * 0.002, -outward,
				head[face], head[face + 1], head[face + 2])
			if hit is Vector3:
				gap = minf(gap, point.distance_to(hit))
		if gap > 0.0035:
			return _fail("Short hair must hug the existing skin instead of floating")
		if model.skin.get_luminance() - colors[i].get_luminance() > 0.19:
			ink += 1
	var triangles := int(nape.mesh.get_faces().size() / 3.0)
	if ink < 18 or triangles != 40:
		return _fail("The fitted nape strip must read as short hair within its mesh budget")
	print("Field hairline: %d vertices with hair tint, %d triangles, clearance ≤3.5 mm." % [ink, triangles])
	print("GSA_OTA_FIELD_HAIRLINE_PASS")
	return true


func _verify_face_tones(model: StreetHuman) -> bool:
	var face: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
	var material := face.material_override as StandardMaterial3D
	var arrays := face.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if face.mesh.get_surface_count() != 1 or material == null or not material.vertex_color_use_as_albedo or 			material.albedo_color != Color.WHITE or material.albedo_texture != null or colors.size() != points.size():
		return _fail("Face pigment must use the existing shell, not an added layer or texture")
	var shades := {}
	var rim := {}
	var shared := {}
	var warmer := 0
	var socket := 0
	for i in points.size():
		var p := points[i]
		var tint := colors[i]
		var key := p.snapped(Vector3.ONE * 0.00001)
		var changed := Vector3(tint.r - model.skin.r, tint.g - model.skin.g, tint.b - model.skin.b)
		if changed.abs().length() > 0.086:
			return _fail("Face pigment overwhelmed a character's complexion")
		if shared.has(key) and shared[key] != tint:
			return _fail("A duplicated face vertex split the pigment")
		shared[key] = tint
		if p.y <= -0.020:
			if changed.abs().length() > 0.007:
				return _fail("Face pigment changed the collar join")
			rim[key] = true
		if p.z < -0.064:
			if p.y >= 0.042 and p.y <= 0.061 and absf(p.x) >= 0.030 and changed.x > 0.008 and changed.y < -0.001:
				warmer += 1
			if absf(p.y - 0.086) < 0.001 and absf(p.x) > 0.024 and absf(p.x) < 0.056 and changed.y < -0.008:
				socket += 1
		shades[tint.to_html(false)] = true
	if rim.size() < 20 or shades.size() < 14 or warmer < 2 or socket < 2:
		return _fail("Face pigment lost its warm cheeks or soft eye shade")
	return true


func _verify_face_paint(model: StreetHuman) -> bool:
	var head := model._head_pivot
	var skin_mesh: MeshInstance3D = head.get_node("FaceSkin")
	var triangles := skin_mesh.mesh.get_faces()
	var painted := 0
	for part in head.get_children():
		if not part.has_meta("painted_on_skin"):
			continue
		painted += 1
		for point: Vector3 in part.mesh.get_faces():
			# Every painted vertex should be within 2.5 mm of the
			# skin along a ray going inward; eyes must not float in profile.
			var attached := false
			for i in range(0, triangles.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(point,
					Vector3.BACK, triangles[i], triangles[i + 1], triangles[i + 2])
				if hit != null and point.distance_squared_to(hit) <= 0.0025 * 0.0025:
					attached = true
					break
			if not attached:
				return _fail("Painted facial detail floated above the cheek: %s at %s" % [model.face_id, point])
	return painted >= 7 or _fail("Face lost its painted eyes, brows or mouth")


func _verify_workwear_drape(sample: Array[StreetHuman]) -> bool:
	var count := 0
	for model in sample:
		var is_dock := model.outfit_id == "dock worker"
		var is_chino := model.outfit_id == "quilted vest"
		var torso: MeshInstance3D = model._body.get_node("StreetTorso")
		var hip: MeshInstance3D = model._leg_rig.get_node("StreetWaist")
		var lip := 0.0
		var hip_width := 0.0
		for point: Vector3 in torso.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if is_equal_approx(point.y, 0.891):
				lip = maxf(lip, absf(point.x))
		for point: Vector3 in hip.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			hip_width = maxf(hip_width, absf(point.x))
		var overhang := lip - hip_width
		if (is_dock and overhang < 0.025) or (not is_dock and overhang > 0.0):
			return _fail("Workwear hem must hang free without widening other outfits")
		for side in 2:
			var leg: MeshInstance3D = model._hips[side].get_node("TrouserCloth")
			var hem: float = -StreetHuman.THIGH - StreetHuman.SHIN + \
				StreetHuman.Footwear.CUTS[0 if model.surveyor else model.variant % 5 + 1].z - 0.012
			var half_width := 0.0
			for point: Vector3 in leg.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if is_equal_approx(point.y, hem + 0.016):
					half_width = maxf(half_width, absf(point.x))
			var width := 0.068 if is_dock else (0.05744 if is_chino else 0.046)
			if absf(half_width - width) > 0.0001:
				return _fail("The dock canvas and chinos must have distinct breaks above the shoe")
		if is_chino:
			if model.trousers.get_luminance() - model.jacket.get_luminance() < 0.085:
				return _fail("The quilted vest's chinos should read separately in street shade")
			print("GSA_OTA_RELAXED_CHINOS_PASS")
		if not is_dock:
			continue
		count += 1
		var front := 0.0
		var back := 0.0
		for point: Vector3 in torso.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if is_equal_approx(point.y, 1.035):
				front = minf(front, point.z)
				back = maxf(back, point.z)
		# Keep the back relatively close while the chest cloth hangs forward.
		print("Dock tee waist: front %.1f mm, back %.1f mm" % [-front * 1000.0, back * 1000.0])
		if front > -0.151 or front < -0.173 or back < 0.137 or back > 0.154 or -front - back < 0.012:
			return _fail("The dock tee needs loose front drape without a bulky lower back")
		print("GSA_OTA_DOCK_TEE_DRAPE_PASS")
		var texture: Texture2D = torso.material_override.albedo_texture
		var pattern := texture.get_image()
		var contrast := pattern.get_pixel(24, 95).get_luminance() - pattern.get_pixel(24, 89).get_luminance()
		if contrast < 0.07 or torso.mesh.get_surface_count() != 1:
			return _fail("The visible undershirt must read on the existing cloth surface")
	if count != 1:
		return _fail("Expected just one loose workwear silhouette")
	print("GSA_OTA_LOOSE_WORKWEAR_PASS")
	return true


func _verify_survey_vest(model: StreetHuman) -> bool:
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	if torso.mesh.get_surface_count() != 1:
		return _fail("Survey pockets added a separate draw surface")
	var finish := torso.material_override as StandardMaterial3D
	var image := finish.albedo_texture.get_image() if finish != null and finish.albedo_texture != null else null
	if image == null or image.get_size() != Vector2i(96, 96) or not image.has_mipmaps():
		return _fail("Field canvas must use the original single mipmapped atlas")
	var bare_sleeve := image.get_pixel(0, 20).get_luminance()
	var back_canvas := image.get_pixel(25, 20).get_luminance()
	# The rear crossbar was replaced by separate muted tabs. Measure the
	# original bright tape on the unchanged shoulder yoke instead.
	var painted_tape := image.get_pixel(24, 25).get_luminance()
	var collar := image.get_pixel(72, 22).get_luminance()
	var right_panel := image.get_pixel(82, 20).get_luminance()
	print("Canvas contrast: rear %.3f, tape %.3f, collar %.3f" % [back_canvas - bare_sleeve, painted_tape - back_canvas, right_panel - collar])
	if back_canvas - bare_sleeve < 0.09 or painted_tape - back_canvas < 0.12 or right_panel - collar < 0.09:
		return _fail("Canvas, exposed undershirt, and tape need distinct readable tones")
	print("GSA_OTA_LAYERED_FIELD_CANVAS_PASS")
	var shirt_value := image.get_pixel(2, 48).get_luminance()
	var rear_value := image.get_pixel(24, 54).get_luminance()
	var front_value := image.get_pixel(64, 60).get_luminance()
	var canvas_contrast := minf(rear_value, front_value) - shirt_value
	var tape_contrast := painted_tape - maxf(rear_value, front_value)
	if canvas_contrast < 0.19 or tape_contrast < 0.045:
		return _fail("The broad field canvas must separate from the shirt without washing out the tape")
	print("Field canvas contrast: shirt %.3f, tape %.3f." % [canvas_contrast, tape_contrast])
	print("GSA_OTA_FIELD_CANVAS_VALUE_PASS")
	# Keep the warmer trim, but the large canvas should read as matte
	# twill with one dominant hip pull rather than two opposing bands.
	var main_canvas := image.get_pixel(24, 54)
	var left_pull := absf(image.get_pixel(12, 68).get_luminance() - image.get_pixel(12, 64).get_luminance())
	var right_pull := image.get_pixel(35, 74).get_luminance() - image.get_pixel(35, 70).get_luminance()
	if main_canvas.g - main_canvas.b > 0.10 or left_pull > 0.045 or right_pull < 0.075:
		return _fail("The muted canvas lost its deeper one-sided drape crease")
	print("GSA_OTA_FIELD_CANVAS_DRAPE_PASS")
	var binding := image.get_pixel(24, 23).get_luminance()
	var yoke_tape := image.get_pixel(24, 25).get_luminance()
	if yoke_tape - binding < 0.22:
		return _fail("The raised rear yoke lost its readable curved tape line")
	var arrays := torso.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var shoulder_curve := -INF
	for i in uv.size():
		if absf(uv[i].x - 0.25) < 0.0001 and is_equal_approx(vertices[i].y, 1.363):
			shoulder_curve = maxf(shoulder_curve, vertices[i].z)
	if shoulder_curve < 0.122 or shoulder_curve > 0.126:
		return _fail("The field vest’s rear yoke must drape above the notebook pocket")
	print("Field vest yoke: %.1f mm rear depth, %.3f tape contrast." % [shoulder_curve * 1000.0, yoke_tape - binding])
	print("GSA_OTA_FIELD_VEST_YOKE_PASS")
	for patch: Vector4 in StreetHuman.Wardrobe.FIELD_POCKETS:
		var samples := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF])
		var rows := [patch.z, 44.0, patch.w]
		for i in uv.size():
			if absf(uv[i].x * 96.0 - patch.x) > 0.001:
				continue
			for j in rows.size():
				if absf(uv[i].y * 96.0 - rows[j]) <= 0.001:
					if weights[i * 4 + 1] > 0.0001:
						return _fail("A utility pocket deforms independently of the chest")
					samples[j] = vertices[i]
		if not samples[0].is_finite() or not samples[1].is_finite() or not samples[2].is_finite():
			return _fail("Field vest pocket did not follow the painted outline")
		var base := samples[0].lerp(samples[2], inverse_lerp(patch.z, patch.w, 44.0))
		var relief := (samples[1].z - base.z) * (1.0 if patch.x == 24.0 else -1.0)
		print("Field vest relief at atlas %d: %.1f mm" % [int(patch.x), relief * 1000.0])
		if relief < 0.009 or relief > 0.018:
			return _fail("A field vest pocket was flat or stuck too far out")
	print("GSA_OTA_FIELD_VEST_RELIEF_PASS")
	var hem := [Vector3.INF, Vector3.INF, Vector3.INF]
	var seams := [1.0 / 6.0, 1.0 / 3.0, 0.75]
	for i in uv.size():
		for j in seams.size():
			if absf(uv[i].x - seams[j]) < 0.0001 and is_equal_approx(uv[i].y, 1.0):
				hem[j] = vertices[i]
	if not hem[0].is_finite() or not hem[1].is_finite() or not hem[2].is_finite():
		return _fail("Field vest hem seam samples are missing")
	var sag: float = hem[1].y - hem[0].y
	if sag < 0.019 or sag > 0.022 or not is_equal_approx(hem[2].y, 0.891):
		return _fail("The rear canvas needs a small asymmetric sag without pulling the front closure.")
	print("GSA_OTA_FIELD_VEST_HIP_DRAPE_PASS")
	return true


func _verify_work_jacket(model: StreetHuman) -> bool:
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	var cloth := torso.material_override as StandardMaterial3D
	if model.outfit_id != "work jacket" or torso.mesh.get_surface_count() != 1 or cloth == null or cloth.albedo_texture == null:
		return _fail("The work jacket layers should share the skinned torso surface")
	var map := cloth.albedo_texture.get_image()
	if map.get_size() != Vector2i(96, 96) or not map.has_mipmaps():
		return _fail("The work jacket needs a mipmapped low-resolution atlas")
	var shirt := map.get_pixel(72, 24).get_luminance()
	if shirt - maxf(map.get_pixel(24, 24).get_luminance(), map.get_pixel(72, 62).get_luminance()) < 0.17:
		return _fail("The pale undershirt must read on the open front, not below the closure or at the back")
	for side in [-1, 1]:
		if map.get_pixel(72 + side * 12, 24).get_luminance() - map.get_pixel(72 + side * 23, 24).get_luminance() < 0.06:
			return _fail("Both collar folds must read against the jacket cloth")
	# The town resident's dyed canvas must not read like the surveyor's
	# khaki field gear in the ordinary sunny sidewalk view.
	var rust := map.get_pixel(24, 54)
	if rust.r - rust.g < 0.105 or rust.g - rust.b > 0.09:
		return _fail("The work jacket should read as chestnut canvas")
	# The lips turn into a shaded opening, then recover into canvas.
	# The lower outer corner returns to the surrounding coat.
	for pocket: int in [58, 77]:
		var lip := map.get_pixel(pocket + 4, 46).get_luminance()
		var opening := map.get_pixel(pocket + 4, 48).get_luminance()
		var cloth_fill := map.get_pixel(pocket + 4, 53).get_luminance()
		var rounded_corner := map.get_pixel(pocket, 56).get_luminance()
		var sewn_bottom := map.get_pixel(pocket + 4, 56).get_luminance()
		if lip - opening < 0.10 or cloth_fill - opening < 0.035 or rounded_corner - sewn_bottom < 0.035:
			return _fail("The chore coat pocket must fold into the original canvas, not form a flat patch")
	print("GSA_OTA_CHORE_POCKET_WELTS_PASS")
	print("GSA_OTA_RUSSET_WORK_JACKET_PASS")
	print("GSA_OTA_OPEN_WORK_JACKET_PASS")
	var arrays := torso.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var collar_points := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF])
	for i in points.size():
		if absf(points[i].y - 1.317) > 0.001:
			continue
		for j in collar_points.size():
			if absf(uv[i].x * 96.0 - (64.0 + 8.0 * j)) < 0.001:
				collar_points[j] = points[i]
	if not collar_points[0].is_finite() or not collar_points[1].is_finite() or not collar_points[2].is_finite():
		return _fail("Work jacket collar samples disappeared")
	var recess := collar_points[1].z - (collar_points[0].z + collar_points[2].z) * 0.5
	if recess < 0.010 or recess > 0.026 or absf(collar_points[0].z - collar_points[2].z) > 0.001:
		return _fail("The jacket folds must stand in front of the undershirt on both sides")
	var hem := INF
	for v: Vector3 in points:
		hem = minf(hem, v.y)
	if hem < 0.800 or hem > 0.810:
		return _fail("The long canvas coat does not hang low over the hip")
	print("Chore coat extends %.1f mm below the common hem, with the original collar relief." % ((0.891 - hem) * 1000.0))
	print("GSA_OTA_LONG_CHORE_COAT_PASS")
	print("Work jacket collar relief: %.1f mm to the tee" % (recess * 1000.0))
	print("GSA_OTA_WORK_COLLAR_RELIEF_PASS")
	return true


func _verify_commuter_shell(model: StreetHuman) -> bool:
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	var cloth := torso.material_override as StandardMaterial3D
	if model.outfit_id != "crossbody commuter" or torso.mesh.get_surface_count() != 1 or cloth == null or cloth.albedo_texture == null:
		return _fail("The commuter shell must share the original skinned torso")
	var map := cloth.albedo_texture.get_image()
	if map.get_size() != Vector2i(96, 96) or not map.has_mipmaps():
		return _fail("The commuter shell must keep the same mipmapped atlas")
	var lining := map.get_pixel(72, 13).get_luminance()
	if lining - maxf(map.get_pixel(24, 13).get_luminance(), map.get_pixel(68, 51).get_luminance()) < 0.13:
		return _fail("The commuter collar must reveal the tee only at the front opening")
	if map.get_pixel(72, 34).get_luminance() - map.get_pixel(70, 38).get_luminance() < 0.25:
		return _fail("The small commuter zipper pull disappeared into its track")
	if map.get_pixel(24, 27).get_luminance() - map.get_pixel(24, 29).get_luminance() < 0.09:
		return _fail("The commuter back lost its shaped yoke seam")
	for pocket in [Vector2i(59, 63), Vector2i(83, 63)]:
		if map.get_pixelv(pocket).get_luminance() > map.get_pixel(pocket.x + 5, pocket.y).get_luminance() - 0.05:
			return _fail("A commuter jacket pocket welt is missing from the front")
	var mesh_vertices := torso.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var hood_depth := 0.0
	for v in mesh_vertices:
		if v.y > 1.40 and v.y < 1.425 and absf(v.x) < 0.010:
			hood_depth = maxf(hood_depth, v.z)
	var crease := map.get_pixel(24, 13).get_luminance()
	var folds := minf(map.get_pixel(18, 13).get_luminance(), map.get_pixel(29, 13).get_luminance())
	if torso.mesh.get_faces().size() != 288 * 3 or hood_depth < 0.130 or hood_depth > 0.143 or folds - crease < 0.20:
		return _fail("The commuter hood should fold off the rear shoulder without adding cloth faces.")
	print("Commuter hood: %.1f mm back depth on the unchanged 288-triangle torso." % (hood_depth * 1000.0))
	print("GSA_OTA_COMMUTER_FOLDED_HOOD_PASS")
	if not _verify_commuter_drop_hem(torso, map):
		return false
	print("GSA_OTA_COMMUTER_SHELL_PASS")
	return true


func _verify_commuter_drop_hem(torso: MeshInstance3D, map: Image) -> bool:
	var arrays := torso.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var weights := arrays[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
	var hem := {}
	var cap := {}
	var rear_min := INF
	var front_min := INF
	for i in vertices.size():
		var at := vertices[i]
		if is_equal_approx(uv[i].y, 1.0):
			if weights[i * 4 + 1] < 0.999:
				return _fail("The anorak hem must follow the hips, not the chest.")
			hem[at.snapped(Vector3.ONE * 0.00001)] = true
			if at.z > 0.085:
				rear_min = minf(rear_min, at.y)
			if at.z < -0.035:
				front_min = minf(front_min, at.y)
		elif uv[i].is_equal_approx(Vector2(0.5, 0.95)):
			cap[at.snapped(Vector3.ONE * 0.00001)] = true
	if hem.size() != 12 or not is_equal_approx(front_min, 0.891) or not is_equal_approx(rear_min, 0.838):
		return _fail("The anorak needs a 53 mm dropped rear hem, with the front zipper line fixed.")
	for point: Vector3 in hem:
		if not cap.has(point):
			return _fail("The dropped hem opened a gap in the lower garment seam.")
	if map.get_pixel(24, 93).get_luminance() - map.get_pixel(24, 80).get_luminance() < 0.045:
		return _fail("The rain hem's contrasting woven binding should read below the hood.")
	print("Commuter rain hem: 53 mm drop behind the unchanged front, closed pelvis-weighted seam.")
	print("GSA_OTA_COMMUTER_DROP_HEM_PASS")
	return true


func _verify_track_jacket(model: StreetHuman) -> bool:
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	var cloth := torso.material_override as StandardMaterial3D
	if model.outfit_id != "track jacket" or torso.mesh.get_surface_count() != 1 or cloth == null or cloth.albedo_texture == null:
		return _fail("Track jacket panels must share the original skinned torso")
	var map := cloth.albedo_texture.get_image()
	if map.get_size() != Vector2i(96, 96) or not map.has_mipmaps():
		return _fail("Track jacket panels must keep a single mipmapped wrap")
	for stripe in [Vector2i(24, 36), Vector2i(60, 34), Vector2i(84, 34), Vector2i(0, 26), Vector2i(48, 26)]:
		var below := map.get_pixel(stripe.x, stripe.y + 6).get_luminance()
		var above := map.get_pixel(stripe.x, stripe.y - 3).get_luminance()
		var piping := map.get_pixelv(stripe).get_luminance()
		if piping - below < 0.15 or above - below < 0.06:
			return _fail("The front and back chevrons must split the yoke cleanly at both side seams")
	for welt in [Vector2i(60, 70), Vector2i(82, 70)]:
		if map.get_pixelv(welt).get_luminance() > map.get_pixel(welt.x, 82).get_luminance() - 0.07:
			return _fail("Both front pocket openings should stand out without a separate mesh")
	# Broad value masses must survive downsampling; piping alone is not enough.
	var small := map.duplicate() as Image
	small.resize(24, 24, Image.INTERPOLATE_LANCZOS)
	for x in [6, 15, 21]:
		var shoulder := small.get_pixel(x, 4)
		var body := small.get_pixel(x, 14)
		if shoulder.get_luminance() - body.get_luminance() < 0.22 or body.g - body.r < 0.10:
			return _fail("Track jacket lost the light canvas over deep petrol balance in its small mip")
	print("GSA_OTA_TRACK_PETROL_VALUE_PASS")
	print("GSA_OTA_TRACK_CHEVRON_PASS")
	return _verify_track_shell_drape(model, torso)


func _verify_track_shell_drape(model: StreetHuman, torso: MeshInstance3D) -> bool:
	var points: PackedVector3Array = torso.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hem := _ring_half_span(points, 0.904, 0.013)
	var body := _ring_half_span(points, 1.035, 0.006)
	var shoulder_y := 1.416 + 0.021 * (StreetHuman.BODY_PROFILES[4].x - 1.0)
	var shoulder := _ring_half_span(points, shoulder_y, 0.005)
	if body.x - hem.x < 0.012 or body.y - hem.y < 0.018 or shoulder.x < 0.175:
		return _fail("The track shell should round over the sleeve and blouse above its fitted hem")
	for joint in model._shoulders:
		var sleeve := joint.get_node("Sleeve") as MeshInstance3D
		var rings: PackedVector3Array = sleeve.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var cuff := _ring_half_span(rings, -0.457, -0.009)
		var fabric := _ring_half_span(rings, -0.376, -0.004)
		if fabric.x - cuff.x < 0.021 or fabric.y - cuff.y < 0.018:
			return _fail("Track sleeve fabric should gather above both elastic cuffs")
	print("GSA_OTA_TRACK_SHELL_DRAPE_PASS")
	return true


func _ring_half_span(points: PackedVector3Array, y: float, z_center: float) -> Vector2:
	var span := Vector2.ZERO
	for point in points:
		if is_equal_approx(point.y, y):
			span = span.max(Vector2(absf(point.x), absf(point.z - z_center)))
	return span


func _verify_quilt_baffles(sample: Array[StreetHuman]) -> bool:
	var vest := sample[5]._body.get_node("StreetTorso") as MeshInstance3D
	var vert: PackedVector3Array = vest.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top := vert[0].y
	var bottom := vert[0].y
	for point in vert:
		top = maxf(top, point.y)
		bottom = minf(bottom, point.y)
	var texture := vest.material_override.albedo_texture.get_image() as Image
	var seams: Array = StreetHuman.Wardrobe.QUILT_BAFFLES
	var smallest := INF
	for i in seams.size() - 1:
		var low: float = seams[i]
		var high: float = seams[i + 1]
		var seam_y := lerpf(top, bottom, low / 96.0)
		var next_y := lerpf(top, bottom, high / 96.0)
		var center_y := 0.5 * (seam_y + next_y)
		var slices := Vector3(INF, INF, INF)
		for point in vert:
			if absf(point.y - seam_y) < 0.00001:
				slices.x = minf(slices.x, point.z)
			if absf(point.y - center_y) < 0.00001:
				slices.y = minf(slices.y, point.z)
			if absf(point.y - next_y) < 0.00001:
				slices.z = minf(slices.z, point.z)
		var depth := 0.5 * (slices.x + slices.z) - slices.y
		var center_tone := texture.get_pixel(23, roundi(0.5 * (low + high))).get_luminance()
		var seam_tone := texture.get_pixel(23, int(low)).get_luminance()
		if not slices.is_finite() or depth < 0.008 or depth > 0.019 or center_tone - seam_tone < 0.035:
			return _fail("Vest panel lost its rounded cloth or stitched edge: band %d, %.3f m" % [i, depth])
		smallest = minf(smallest, depth)
	print("Quilted vest: %d shaped baffles, at least %.1f mm of padding." % [seams.size() - 1, 1000.0 * smallest])
	var shoulder_knit := texture.get_pixel(2, 22)
	var upper_vest := texture.get_pixel(61, 22)
	var neck_knit := texture.get_pixel(72, 10)
	var zip_rim := texture.get_pixel(70, 37)
	var zip_teeth := texture.get_pixel(72, 37)
	if upper_vest.r - shoulder_knit.r < 0.09 or upper_vest.r - neck_knit.r < 0.09 or \
			zip_teeth.get_luminance() - zip_rim.get_luminance() < 0.11:
		return _fail("Quilted vest lost the cutaway knit and contrasting front zip")
	var sleeves := sample[5].find_children("Sleeve", "MeshInstance3D", true, false)
	if sleeves.size() != 2:
		return _fail("Quilted vest should retain both rolled sleeves")
	var knit := WardrobeGrain.cloth_tone(sample[5].jacket,4,false)
	var fabric: Texture2D = sleeves[0].material_override.albedo_texture
	if fabric == null or fabric != sleeves[1].material_override.albedo_texture or fabric.get_image().get_size() != Vector2i(48,48) \
			or not fabric.get_image().has_mipmaps() or fabric != WardrobeGrain.quilt_sleeve_texture(knit):
		return _fail("Both quilt sleeves need the same prepared slate knit")
	var swatch_tone := fabric.get_image().get_pixel(2,10)
	if Vector3(swatch_tone.r,swatch_tone.g,swatch_tone.b).distance_to(Vector3(knit.r,knit.g,knit.b)) > 0.08:
		return _fail("The textured sleeve diverged from the original slate underlayer")
	var skin: Color = sample[5].skin
	if knit.b-knit.r < 0.06 or \
			Vector3(knit.r, knit.g, knit.b).distance_to(Vector3(skin.r, skin.g, skin.b)) < 0.20:
		return _fail("Slate knit needs to read separately from bare forearms")
	for swatch in [shoulder_knit, neck_knit]:
		if Vector3(swatch.r, swatch.g, swatch.b).distance_to(Vector3(knit.r, knit.g, knit.b)) > 0.08:
			return _fail("The exposed underlayer must match the rolled sleeves")
	print("GSA_OTA_QUILT_SLATE_KNIT_PASS")
	print("GSA_OTA_BOUND_QUILT_VEST_PASS")
	print("GSA_OTA_SCULPTED_QUILT_BAFFLES_PASS")
	return true


func _verify_cast_footwear(sample: Array[StreetHuman]) -> bool:
	var cuts := {}
	var labels := {}
	for model in sample:
		for side in 2:
			var ankle := model._ankles[side]
			if not _verify_ankle_fit(model, side):
				return false
			var shoe: MeshInstance3D = ankle.get_node_or_null("StreetShoe")
			if shoe == null or shoe.mesh.get_surface_count() != 1 or not shoe.material_override.vertex_color_use_as_albedo:
				return _fail("A shoe lost its single-surface leather and sole shading")
			var arrays := shoe.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var sole_z := Vector2(INF, -INF)
			var style_colors := {}
			var top := -INF
			var span := Vector2(INF, -INF)
			for i in points.size():
				var p := points[i]
				top = maxf(top, p.y)
				span.x = minf(span.x, p.x)
				span.y = maxf(span.y, p.x)
				style_colors[colors[i].to_html(false)] = true
				if p.y < -StreetHuman.SOLE_HEIGHT - 0.0001:
					return _fail("Shoe geometry extended below its planted sole")
				if absf(p.y + StreetHuman.SOLE_HEIGHT) < 0.0001:
					sole_z.x = minf(sole_z.x, p.z)
					sole_z.y = maxf(sole_z.y, p.z)
			if sole_z.distance_to(Vector2(-0.183, 0.069)) > 0.001:
				return _fail("Shoe toe/heel no longer matches the actual gait support")
			if style_colors.size() < 7:
				return _fail("Toe, panels and sole all used the same shading")
			var label: String = shoe.material_override.resource_name
			labels[label] = true
			cuts[Vector2(span.y - span.x, top).snapped(Vector2.ONE * 0.002)] = true
	if cuts.size() != sample.size() or labels.size() != sample.size() or not labels.has("field boot"):
		return _fail("The cast needed distinct shoe cuts, not palette swaps")
	print("GSA_OTA_DISTINCT_FOOTWEAR_PASS")
	return true


func _verify_ankle_fit(model: StreetHuman, side: int) -> bool:
	var ankle := model._ankles[side]
	var leg: MeshInstance3D = model._hips[side].get_node("TrouserCloth")
	var rig := model._trouser_rigs[side]
	var data := leg.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var ring := {}
	for i in points.size():
		if weights[i * 4 + 2] > 0.999 and Vector2(points[i].x, points[i].z + 0.006).length() > 0.02:
			ring[points[i].snapped(Vector3.ONE * 0.00001)] = true
	if ring.size() != 8:
		return _fail("The trouser hem was not attached along the whole ankle")
	var collar: float = StreetHuman.Footwear.CUTS[0 if model.surveyor else model.variant % 5 + 1].z
	var before := ankle.rotation
	var max_shift := 0.0
	for tilt in [-0.40, 0.36]:
		ankle.rotation = Vector3(tilt, 0.09, 0.06)
		model._fit_ankle(side)
		var matrix := rig.get_bone_global_pose(2) * leg.skin.get_bind_pose(2)
		for point: Vector3 in ring:
			var target := point + Vector3.UP * (StreetHuman.THIGH + StreetHuman.SHIN)
			var actual := ankle.to_local(leg.to_global(matrix * point))
			max_shift = maxf(max_shift, actual.distance_to(target))
			if absf(actual.y - (collar - 0.012)) > 0.001 or 					Vector2(actual.x / 0.046, (actual.z + 0.006) / 0.052).length() > 0.92:
				ankle.rotation = before
				model._fit_ankle(side)
				return _fail("Trouser hem escaped the shoe collar during a turn or lift")
	ankle.rotation = before
	model._fit_ankle(side)
	return max_shift <= 0.001 or _fail("The trouser hem did not follow the ankle bone")


func _verify_field_cargo_relief(model: StreetHuman) -> bool:
	for side in 2:
		var leg: MeshInstance3D = model._hips[side].get_node("TrouserCloth")
		if leg.mesh.get_surface_count() != 1 or leg.mesh.get_faces().size() != 208 * 3:
			return _fail("The cargo pocket left the original trouser surface.")
		var data := leg.mesh.surface_get_arrays(0)
		var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var weights := data[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array
		var outside := -1.0 if side == 0 else 1.0
		var spans := Vector2.ZERO
		for i in points.size():
			var p := points[i]
			if not is_equal_approx(p.y, -0.253):
				continue
			var x := outside * p.x
			spans.x = maxf(spans.x, x)
			spans.y = maxf(spans.y, -x)
			if x > 0.084 and (absf(uv[i].x - roundf(uv[i].x)) > 0.001 or weights[i * 4] < 0.999):
				return _fail("A cargo pocket left its outseam or pulled on the lower leg.")
		if not is_equal_approx(spans.x, 0.091) or not is_equal_approx(spans.y, 0.071):
			return _fail("Survey cargo relief needs a raised outside pocket, not a wider whole leg.")
		# Test the broad break rather than the tiny grain or the whole palette.
		var atlas := (leg.material_override as StandardMaterial3D).albedo_texture.get_image()
		for x in [16, 48]:
			var raised := atlas.get_pixel(x, 47).get_luminance()
			var folded := atlas.get_pixel(x, 51).get_luminance()
			if raised - folded < 0.045:
				return _fail("The survey trousers need readable front and rear knee folds.")
		print("Field cargo pocket %d: %.1f mm outer lift on the original thigh seam." % [side, (spans.x - spans.y) * 1000.0])
	print("GSA_OTA_FIELD_TROUSER_FOLDS_PASS")
	print("GSA_OTA_FIELD_CARGO_RELIEF_PASS")
	return true


func _verify_trouser_patterns(sample: Array[StreetHuman]) -> bool:
	var names := {}
	var wardrobe = StreetHuman.Wardrobe
	var swatches := {}
	for model in sample:
		var first: Material
		for side in 2:
			var leg: MeshInstance3D = model._hips[side].get_node("TrouserCloth")
			var cloth: StandardMaterial3D = leg.material_override
			if cloth.albedo_texture == null or cloth.albedo_texture.get_size() != Vector2(64, 80) or 					not cloth.texture_repeat or leg.mesh.get_surface_count() != 1:
				return _fail("Trousers lost their small, one-surface cloth pattern")
			if side == 0:
				first = cloth
			elif cloth != first:
				return _fail("Mirrored trouser legs should share a material")
			var arrays := leg.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var outer := -1.0 if side == 0 else 1.0
			var found := 0
			for i in verts.size():
				if absf(verts[i].y + 0.061) > 0.0001:
					continue
				if verts[i].x * outer > 0.074:
					if absf(uvs[i].x - roundf(uvs[i].x)) > 0.001:
						return _fail("Trouser seam did not align with the outside leg")
					found += 1
				elif absf(verts[i].x) < 0.0001 and verts[i].z < -0.070:
					if absf(fposmod(uvs[i].x, 1.0) - 0.75) > 0.001:
						return _fail("Trouser knee fades should face forward on both legs")
					found += 1
			if found < 2:
				return _fail("Trouser UV test did not cover the outseam and knee")
			names[cloth.resource_name] = true
		if model.outfit_id == "track jacket" and not _verify_track_leg_coverage(model):
			return false
		var swatch: ImageTexture = wardrobe.trouser_texture(Color("#4b5054"), model.variant % 5, model.surveyor)
		if swatch != wardrobe.trouser_texture(Color("#4b5054"), model.variant % 5, model.surveyor):
			return _fail("The same trouser pattern was rendered into separate textures")
		var pixels := swatch.get_image()
		if pixels == null or not pixels.has_mipmaps():
			return _fail("Trouser swatches lacked consistent mipmapped image data")
		swatches[pixels.get_data().hex_encode().sha256_text()] = true
	if names.size() != sample.size() or swatches.size() != sample.size() or not names.has("survey cargo"):
		return _fail("Character trousers must differ by pattern, not just by dye color")
	if not _verify_field_cargo_relief(sample[0]):
		return false
	print("GSA_OTA_DISTINCT_TROUSER_PATTERNS_PASS")
	return true


func _verify_track_leg_coverage(model: StreetHuman) -> bool:
	# Read the assembled legs' actual UVs and skin palette. Protect the large
	# shorts / exposed calf / sock breaks, not particular atlas rows or dye.
	for side in 2:
		var leg: MeshInstance3D = model._hips[side].get_node("TrouserCloth")
		var cloth: StandardMaterial3D = leg.material_override
		var atlas := cloth.albedo_texture.get_image()
		var arrays := leg.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bounds := leg.mesh.get_aabb()
		var samples := [{}, {}, {}]
		for i in points.size():
			var down := 1.0 - inverse_lerp(bounds.position.y, bounds.end.y, points[i].y)
			var band := -1
			if down >= 0.22 and down <= 0.43:
				band = 0 # Thigh, above the shorts hem.
			elif down >= 0.53 and down <= 0.82:
				band = 1 # Broad mid/lower calf.
			elif down >= 0.90 and down <= 0.99:
				band = 2 # Above the shoe collar, excluding the cuff edge.
			if band < 0:
				continue
			var pixel := Vector2i(floori(fposmod(uvs[i].x, 1.0) * atlas.get_width()),
					floori(fposmod(uvs[i].y, 1.0) * atlas.get_height()))
			samples[band][pixel] = true
		var skin := Vector3(model.skin.r, model.skin.g, model.skin.b)
		for band in 3:
			var skin_like := 0
			var distinct := 0
			for pixel: Vector2i in samples[band]:
				var color := atlas.get_pixelv(pixel)
				var distance := skin.distance_to(Vector3(color.r, color.g, color.b))
				skin_like += int(distance <= 0.075)
				distinct += int(distance >= 0.12)
			var count: int = samples[band].size()
			var hits := skin_like if band == 1 else distinct
			if count < 6 or hits * 4 < count * 3:
				return _fail("Track resident's %s should read as %s across the leg (side %d, %d/%d samples)" %
						[["thigh", "calf", "ankle"][band], ["shorts", "exposed skin", "sock"][band], side, hits, count])
	return true


func _verify_knee_cloth(model: StreetHuman) -> bool:
	for side in 2:
		var leg: MeshInstance3D = model._hips[side].get_node_or_null("TrouserCloth")
		var rig := model._trouser_rigs[side]
		if leg == null or leg.get_node_or_null(leg.skeleton) != rig or leg.get_skin_reference() == null:
			return _fail("Trouser mesh was not bound to its knee")
		var arrays := leg.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if weights.size() != vertices.size() * 4 or leg.skin.get_bind_count() != 3:
			return _fail("Trouser rings did not carry both bone weights")
		if not _verify_trouser_normals(vertices, arrays[Mesh.ARRAY_NORMAL]):
			return false
		var original_bend := model._knees[side].rotation.x
		model._bend_knee(side, 0.0)
		rig.force_update_all_bone_transforms()
		var original_ankle := rig.get_bone_global_pose(2) * leg.skin.get_bind_pose(2)
		model._bend_knee(side, -0.72)
		rig.force_update_all_bone_transforms()
		var transform := rig.get_bone_global_pose(1) * leg.skin.get_bind_pose(1)
		var ankle_transform := rig.get_bone_global_pose(2) * leg.skin.get_bind_pose(2)
		var longest_cuff_move := 0.0
		var blend_rings := {}
		for i in vertices.size():
			var weight := weights[i * 4 + 1]
			var vertex := vertices[i]
			var ankle_weight := weights[i * 4 + 2]
			if absf(weight + ankle_weight + weights[i * 4] - 1.0) > 0.00004:
				return _fail("Garment skin weights did not add to one")
			if vertex.y > -0.55 and weight > 0.01 and weight < 0.99:
				blend_rings[snappedf(vertex.y, 0.001)] = true
			elif vertex.y < -0.60 and weight + ankle_weight > 0.99:
				var posed := (transform * vertex) * weight + (ankle_transform * vertex) * ankle_weight
				var unbent := vertex * weight + (original_ankle * vertex) * ankle_weight
				var intended := Basis(Vector3.RIGHT, -0.72) * (unbent + Vector3.UP * StreetHuman.THIGH)
				intended -= Vector3.UP * StreetHuman.THIGH
				if posed.distance_to(intended) > 0.001:
					return _fail("The lower cloth failed to rotate about the knee")
				longest_cuff_move = maxf(longest_cuff_move, unbent.distance_to(posed))
			elif vertex.y > -0.30 and weight > 0.001:
				return _fail("Knee bend incorrectly pulled the upper leg")
		model._bend_knee(side, original_bend)
		var collar: float = StreetHuman.Footwear.CUTS[0 if model.surveyor else model.variant % 5 + 1].z
		if blend_rings.size() != 3 or longest_cuff_move < 0.68 * (StreetHuman.SHIN - collar + 0.012):
			return _fail("Trouser cloth did not blend across the knee while following the shin")
	return true


func _verify_trouser_normals(vertices: PackedVector3Array, normals: PackedVector3Array) -> bool:
	# Use actual indexed-render vertices. Duplicates at the mirrored UV seam and
	# the two adjoining strips must light as the same cloth after skinning.
	var bottom := INF
	var top := -INF
	for vertex in vertices:
		bottom = minf(bottom, vertex.y)
		top = maxf(top, vertex.y)
	var seen := {}
	var rings := {}
	var seam_copies := 0
	for i in vertices.size():
		var vertex := vertices[i]
		if is_equal_approx(vertex.y, bottom) or is_equal_approx(vertex.y, top):
			continue # Cut faces at the ankle and buried top have hard normals.
		var normal := normals[i]
		var key := vertex.snapped(Vector3.ONE * 0.00001)
		if seen.has(key):
			if normal.distance_to(seen[key]) > 0.002:
				return _fail("Trouser lighting split at a shared cloth ring (difference %.3f)" % normal.distance_to(seen[key]))
			seam_copies += 1
		seen[key] = normal
		rings[snappedf(vertex.y, 0.001)] = true
		if absf(normal.length() - 1.0) > 0.002:
			return _fail("A cloth normal lost its unit length")
	# The mesh indexes matching interior vertices but preserves the UV seam.
	return (seen.size() == 88 and rings.size() == 11 and seam_copies >= 11) or \
		_fail("Normal check missed an interior trouser ring or its texture seam")


func _verify_arm_cloth(model: StreetHuman) -> bool:
	var track := model.outfit_id == "track jacket"
	var track_surface: Material
	var dock_surface: Material
	for side in 2:
		var sleeve: MeshInstance3D = model._shoulders[side].get_node_or_null("Sleeve")
		var hand: MeshInstance3D = model._shoulders[side].get_node_or_null("ForearmAndHand")
		var rig := model._arm_rigs[side]
		if sleeve == null or hand == null or sleeve.get_node_or_null(sleeve.skeleton) != rig or \
				hand.get_node_or_null(hand.skeleton) != rig or sleeve.get_skin_reference() == null or \
				hand.get_skin_reference() == null:
			return _fail("Sleeve and forearm were not attached to the same elbow")
		if track:
			if not _verify_track_sleeve(sleeve, side):
				return false
			if side == 0:
				track_surface = sleeve.material_override
			elif sleeve.material_override != track_surface:
				return _fail("The track jacket did not share its sleeve material")
		var short := model.outfit_id == "dock worker"
		if short:
			if side == 0:
				dock_surface = sleeve.material_override
				if not _verify_dock_yoke(model, sleeve):
					return false
			elif sleeve.material_override != dock_surface:
				return _fail("Both dock crew sleeves should share one sleeve texture")
		var rolled := model.surveyor or model.outfit_id == "quilted vest" or (model.outfit_id == "work jacket" and side == 0)
		var cuff := StreetHuman.DOCK_TEE_CUFF if short else (-0.341 if rolled else -0.457)
		var cuff_bone := 0 if short else 1
		var fabric_ring := _cuff_edge(sleeve, cuff, cuff_bone)
		var hand_ring := _cuff_edge(hand, cuff, cuff_bone)
		if fabric_ring.size() != 8 or hand_ring.size() != 8:
			return _fail("The open cuff must have eight shared edges on its intended arm bone")
		for vertex: Vector3 in fabric_ring:
			if not hand_ring.has(vertex):
				return _fail("Sleeve fabric did not meet the skin at the exact cuff edge")
		var bend_surface := hand if short else sleeve
		var arrays := bend_surface.mesh.surface_get_arrays(0)
		var blend_rings := {}
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var influence := weights[i * 4 + 1]
			if influence > 0.01 and influence < 0.99:
				blend_rings[snappedf(vertices[i].y, 0.001)] = true
		if blend_rings.size() != 3:
			return _fail("The continuous arm surface did not blend across the elbow")
		if short and (cuff + StreetHuman.UPPER_ARM < 0.070 or sleeve.mesh.get_aabb().position.y < cuff - 0.001):
			return _fail("Dock work tee must reveal the elbow and leave the wrist free")
		if not _verify_arm_profile_normals(sleeve, hand) or not _verify_hand_shape(hand, -1.0 if side == 0 else 1.0, model.player_jog_hands,
				not model.surveyor and model.outfit_id == "quilted vest",
				not model.surveyor and model.outfit_id == "track jacket",
				not model.surveyor and model.outfit_id == "crossbody commuter"):
			return false
	if model.outfit_id == "work jacket":
		print("GSA_OTA_WORK_COAT_ONE_CUFF_PASS")
	return true


func _verify_dock_yoke(model: StreetHuman, sleeve: MeshInstance3D) -> bool:
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	var upper := torso.material_override as StandardMaterial3D
	var arm := sleeve.material_override as StandardMaterial3D
	if upper == null or arm == null or upper.albedo_texture == null or arm.albedo_texture == null or +			torso.mesh.get_surface_count() != 1 or sleeve.mesh.get_surface_count() != 1:
		return _fail("Dock tee panels must stay on the existing skinned torso and sleeve surfaces")
	var atlas := upper.albedo_texture.get_image()
	var swatch := arm.albedo_texture.get_image()
	if swatch.get_size() != Vector2i(48, 48) or not swatch.has_mipmaps():
		return _fail("Dock sleeves need a small mipmapped swatch")
	for side_x in [0, 48, 95]:
		var panel := atlas.get_pixel(side_x, 27)
		var sleeve_color := swatch.get_pixel(24, 11)
		if panel.b - panel.r < 0.06 or absf(panel.get_luminance() - sleeve_color.get_luminance()) > 0.07:
			return _fail("The slate shoulder panels should match the sleeves at both wrapped seams")
	for center_x in [24, 72]:
		var fabric := atlas.get_pixel(center_x, 27)
		if fabric.r - fabric.b < 0.12:
			return _fail("The front and back of the dock tee should separate from its slate yoke")
	if swatch.get_pixel(24, 39).get_luminance() - swatch.get_pixel(24, 46).get_luminance() < 0.04:
		return _fail("The dock tee should have a dark folded cuff above the bare elbow")
	# One woven tie passes over the second; the light strand switches
	# sides across the back while the clay tee stays visible above them.
	var upper_tie := atlas.get_pixel(18, 23).get_luminance() - atlas.get_pixel(31, 23).get_luminance()
	var lower_tie := atlas.get_pixel(30, 47).get_luminance() - atlas.get_pixel(19, 47).get_luminance()
	if upper_tie < 0.09 or lower_tie < 0.09 or atlas.get_pixel(24, 23).r - atlas.get_pixel(24, 23).b < 0.12:
		return _fail("Dock apron needs two readable woven ties over the clay tee")
	print("GSA_OTA_DOCK_APRON_WEBBING_PASS")
	print("GSA_OTA_DOCK_YOKE_PASS")
	return true


func _verify_track_sleeve(sleeve: MeshInstance3D, side: int) -> bool:
	var cloth := sleeve.material_override as StandardMaterial3D
	if cloth == null or cloth.albedo_texture == null or sleeve.mesh.get_surface_count() != 1:
		return _fail("Track sleeve piping must be part of the skinned cloth surface")
	var img := cloth.albedo_texture.get_image()
	if img.get_size() != Vector2i(64, 96) or not img.has_mipmaps():
		return _fail("Track sleeve needs a low-resolution mipmapped cloth swatch")
	for y in [17, 48, 83]:
		var base := img.get_pixel(19, y).get_luminance()
		if minf(img.get_pixel(4, y).get_luminance(), img.get_pixel(59, y).get_luminance()) - base < 0.15:
			return _fail("The wrapped piping threads did not survive along the whole sleeve")
	if img.get_pixel(4, 93).get_luminance() > img.get_pixel(4, 83).get_luminance() - 0.20:
		return _fail("Track jacket piping must stop before the dark cuff")
	var surface := sleeve.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV]
	var outside_sign := -1.0 if side == 0 else 1.0
	var elbow_seam := false
	for i in vertices.size():
		var v := vertices[i]
		if absf(v.y + StreetHuman.UPPER_ARM) > 0.001 or v.x * outside_sign < 0.050:
			continue
		if absf(uv[i].x - roundf(uv[i].x)) > 0.001:
			return _fail("Track jacket piping is not centered on the outside seam of both elbows")
		elbow_seam = true
	if not elbow_seam:
		return _fail("No skinned outer elbow seam was checked for the track jacket")
	if side == 1:
		print("GSA_OTA_TRACK_SLEEVE_PIPING_PASS")
	return true


func _verify_arm_profile_normals(sleeve: MeshInstance3D, forearm: MeshInstance3D) -> bool:
	# Uneven cross-sections share a lighting normal at each point. Only compare
	# within a surface: the hidden sleeve cap, wrist, fingers, and cloth/skin
	# material break need not have the same shading as the open profiles.
	for part in [sleeve, forearm]:
		var arrays: Array = part.mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var shared := {}
		for i in positions.size():
			var p := positions[i]
			if (part == sleeve and p.y >= 0.0549) or (part == forearm and p.y < -0.4729):
				continue
			var key := p.snapped(Vector3.ONE * 0.00001)
			if shared.has(key) and normals[i].distance_to(shared[key]) > 0.002:
				return _fail("An arm ring split the lighting at the same mesh point")
			shared[key] = normals[i]
		if shared.size() < 8:
			return _fail("Arm normal check did not sample one complete ring")
	return true


func _verify_hand_shape(hand: MeshInstance3D, side: float, player_fingers: bool, quilt_fingers: bool, track_fingers: bool, commuter_fingers: bool) -> bool:
	if hand.mesh.get_surface_count() != 1:
		return _fail("Hand detail exceeded its single-surface budget")
	var arrays := hand.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	# The five rounded end caps are different lengths and locations, not a
	# texture painted onto a mitten. The thumb must mirror between the hands.
	var tips: Array[Vector3] = [
		Vector3(-side * 0.012, -0.610, -0.043), Vector3(-side * 0.012, -0.622, -0.026),
		Vector3(-side * 0.012, -0.615, -0.009), Vector3(-side * 0.012, -0.597, 0.007),
		Vector3(-side * 0.020, -0.576, -0.064)]
	# The quilted resident flexes the same five distinct mirrored caps.
	# Keep all other outfits at the original exact five coordinates.
	if quilt_fingers:
		tips = [Vector3(-side * 0.025274427, -0.610, -0.043), Vector3(-side * 0.026, -0.622, -0.026),
			Vector3(-side * 0.025742686, -0.615, -0.009), Vector3(-side * 0.023196292, -0.597, 0.007),
			Vector3(-side * 0.026397216, -0.576, -0.064)]
	elif track_fingers:
		# Independently pinned distal cap coordinates for the track jacket.
		# Keep the same strict distinct positions, mirror and bone weights.
		tips = [Vector3(-side * 0.020177710, -0.610, -0.043), Vector3(-side * 0.022981504, -0.622, -0.026),
			Vector3(-side * 0.025569555, -0.615, -0.009), Vector3(-side * 0.024564170, -0.597, 0.007),
			Vector3(-side * 0.023655552, -0.576, -0.064)]
	elif commuter_fingers:
		# Independent numerical witnesses for the satchel-side and free
		# hand caps. Keep the same positions and bone checks for every digit.
		var x: Array = [0.019941173,0.023450863,0.026881202,0.026093005,0.023454497] if side < 0.0 else \
			[0.017294115,0.019633909,0.021920801,0.021395337,0.022302998]
		for i in tips.size():
			tips[i].x = -side*x[i]
	for tip: Vector3 in tips:
		var found := false
		for i in points.size():
			if points[i].distance_to(tip) >= 0.0001:
				continue
			var at := i * 4
			if weights[at + 1] > 0.999:
				found = true
				break
			# Only the player adds the forearm child. Count this exact
			# influence with its parent, never a different bone.
			if player_fingers and bones[at + 1] == 1 and bones[at + 2] == 3 \
					and weights[at] == 0.0 and weights[at + 3] == 0.0 \
					and weights[at + 2] > 0.0 \
					and absf(weights[at + 1] + weights[at + 2] - 1.0) < 0.000001:
				found = true
				break
		if not found:
			return _fail("Hand geometry lost a shaped thumb or fingertip")
	return true


func _cuff_edge(mesh: MeshInstance3D, cuff: float, expected_bone: int) -> Dictionary:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var edge := {}
	for i in verts.size():
		var vertex := verts[i]
		if absf(vertex.y - cuff) < 0.0001:
			if weights.size() != verts.size() * 4 or weights[i * 4 + expected_bone] < 0.999:
				return {}
			edge[vertex.snapped(Vector3.ONE * 0.00001)] = true
	return edge


func _verify_shoulder_seams(sample: Array[StreetHuman]) -> bool:
	var max_shift := 0.0
	var rigid_shift := 0.0
	for model in sample:
		for pose in 4:
			match pose:
				0:
					model.stride(0.0, 0.0, 0.0)
					model.rest(1.6, 1.0)
				1: model.walk(0.19, 1.0)
				2: model.jog(0.23, 1.0)
				3: model.seated_at_wheel(0.7, Vector3(-0.18, 1.29, -0.39), Vector3(0.18, 1.29, -0.39))
			for side in 2:
				var sleeve: MeshInstance3D = model._shoulders[side].get_node("Sleeve")
				var rig := model._arm_rigs[side]
				var arrays := sleeve.mesh.surface_get_arrays(0)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var pinned := {}
				var blends := {}
				var joint := rig.get_bone_global_pose(2) * sleeve.skin.get_bind_pose(2)
				for i in points.size():
					var mark := points[i]
					var influence := weights[i * 4 + 2]
					if influence > 0.999:
						if Vector2(mark.x, mark.z - 0.009).length() < 0.02:
							continue
						pinned[mark.snapped(Vector3.ONE * 0.00001)] = true
						var intended := model._shoulder_rest[side] * mark
						var fitted := model._shoulders[side].transform * joint * mark
						max_shift = maxf(max_shift, fitted.distance_to(intended))
						rigid_shift = maxf(rigid_shift, (model._shoulders[side].transform * mark).distance_to(intended))
					elif influence > 0.01:
						blends[snappedf(mark.y, 0.001)] = true
				if pinned.size() != 8 or blends.size() != 3:
					return _fail("Sleeve needed a full attached shoulder seam with three blend rings")
		for side in 2:
			model._shoulders[side].transform = model._shoulder_rest[side]
		model.stride(0.0, 0.0, 0.0)
	if max_shift > 0.006 or rigid_shift < 0.034:
		return _fail("Shoulder seam moved %.3f m (rigid control %.3f m)" % [max_shift, rigid_shift])
	print("Shoulder seams moved %.4f m; rigid control moved %.4f m" % [max_shift, rigid_shift])
	print("GSA_OTA_SHOULDER_SEAMS_PASS")
	return true


func _verify_rendered_skin(mesh: MeshInstance3D, rig: Skeleton3D, min_motion: float) -> bool:
	# The dummy headless renderer cannot bake matrices. This runs in the
	# graphical job, against the skin actually used by the mesh instance.
	var skinned := mesh.bake_mesh_from_current_skeleton_pose()
	if skinned == null:
		return _fail("Could not bake the rendered pose of " + String(mesh.name))
	var arrays := mesh.mesh.surface_get_arrays(0)
	var before: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var after: PackedVector3Array = skinned.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var matrices: Array[Transform3D] = []
	for binding in mesh.skin.get_bind_count():
		matrices.append(rig.get_bone_global_pose(binding) * mesh.skin.get_bind_pose(binding))
	if before.size() != after.size():
		return _fail("Joint pose changed the topology of " + String(mesh.name))
	var biggest_motion := 0.0
	for i in before.size():
		var expected := Vector3.ZERO
		for slot in range(i * 4, i * 4 + 4):
			if weights[slot] > 0.0:
				expected += matrices[bones[slot]] * before[i] * weights[slot]
		if expected.distance_to(after[i]) > 0.001:
			return _fail("Rendered mesh did not follow the weights of " + String(mesh.name))
		biggest_motion = maxf(biggest_motion, before[i].distance_to(after[i]))
	if biggest_motion < min_motion:
		return _fail("The graphics job rendered a rigid " + String(mesh.name))
	return true


func _capture_character_lineup(sample: Array[StreetHuman]) -> bool:
	var view := SubViewport.new()
	view.size = Vector2i(960, 540)
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var stage := WorldEnvironment.new()
	stage.environment = Environment.new()
	stage.environment.background_mode = Environment.BG_COLOR
	stage.environment.background_color = Color("#434d50")
	stage.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	stage.environment.ambient_light_color = Color("#bec4c1")
	stage.environment.ambient_light_energy = 0.62
	view.add_child(stage)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.58
	view.add_child(camera)
	camera.position = Vector3(0, 1.12, -5)
	camera.look_at(Vector3(0, 0.875, 0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-32, 147, 0)
	light.light_energy = 1.25
	light.light_color = Color("#fff1d8")
	view.add_child(light)
	var figures: Array[StreetHuman] = []
	for i in sample.size():
		var original := sample[i]
		var model := StreetHuman.new()
		model.jacket = original.jacket
		model.trousers = original.trousers
		model.skin = original.skin
		model.hair = original.hair
		model.variant = original.variant
		model.surveyor = original.surveyor
		model.scale = original.scale
		model.position.x = (2.5 - i) * 0.69
		model.rotation_degrees.y = [-14.0, 6.0, -15.0, 10.0, -22.0, 26.0][i]
		view.add_child(model)
		figures.append(model)
		model.stride(0.70 + i * 0.50, 0.65, 0.28)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-characters.png")) != OK:
		view.queue_free()
		return _fail("Could not render the street character lineup")
	if not await _capture_body_profiles(view, camera, figures) or not await _capture_fitted_waist(view, camera, figures) or \
			not await _capture_trouser_patterns(view, camera, figures) or not await _capture_shoe_lineup(view, camera, figures):
		view.queue_free()
		return false
	view.size = Vector2i(1440, 400)
	camera.size = 0.56
	camera.position.y = 1.61
	camera.look_at(Vector3(0, 1.585, 0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.31
		model.rotation_degrees.y = [-14.0, 6.0, -15.0, 10.0, -22.0, 26.0][i]
		model.stride(0.0, 0.0, 0.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	image = view.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-faces.png")) != OK:
		view.queue_free()
		return _fail("Could not render the street character faces")
	var heads_ok := await _capture_head_angles(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_face_sculpt(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_lip_contours(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_ear_profiles(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_neckline(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_shoulder_roll(view, camera, figures)
	if heads_ok:
		heads_ok = await _capture_resident_gaits(view, camera, figures)
	for figure in figures:
		figure.queue_free()
	if not heads_ok:
		view.queue_free()
		return false
	var poses_ok := await _capture_blink_poses(view, camera)
	if poses_ok:
		poses_ok = await _capture_relaxed_hands(view, camera)
	if poses_ok:
		poses_ok = await _capture_jog_turn(view, camera)
	if poses_ok:
		poses_ok = await _capture_jog_poses(view, camera)
	if poses_ok:
		poses_ok = await _capture_idle_poses(view, camera)
	if poses_ok:
		poses_ok = await _capture_arm_cloth(view, camera)
	if poses_ok:
		poses_ok = await _capture_foot_contacts(view, camera)
	if poses_ok:
		poses_ok = await _capture_turn_poses(view, camera)
	view.queue_free()
	return poses_ok


func _capture_shoe_lineup(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1280, 450)
	camera.size = 0.64
	camera.position = Vector3(0, 0.40, -5.0)
	camera.look_at(Vector3(0, 0.18, 0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.265
		model.rotation_degrees.y = [64.0, -48.0, 73.0, -68.0, 48.0, -56.0][i]
		model.walk(0.04 + i * 0.13, 0.60)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var reference := figures[0]
	if not _verify_rendered_skin(reference._hips[0].get_node("TrouserCloth"), reference._trouser_rigs[0], 0.025):
		return false
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-footwear.png")) != OK:
		return _fail("Could not render the six shaped footwear cuts")
	print("GSA_OTA_RENDERED_FOOTWEAR_PASS")
	return true


func _capture_trouser_patterns(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1280, 480)
	camera.size = 1.04
	camera.position = Vector3(0.0, 0.78, -5.0)
	camera.look_at(Vector3(0.0, 0.53, 0.0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.49
		model.rotation_degrees.y = [47.0, 133.0, 14.0, -20.0, -60.0, 18.0][i]
		model.walk(0.14 + i * 0.16, 0.82)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-trouser-fabrics.png")) != OK:
		return _fail("Could not render the six original trouser treatments")
	print("GSA_OTA_RENDERED_TROUSER_PATTERNS_PASS")
	return true


func _capture_fitted_waist(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1280, 420)
	camera.size = 0.94
	camera.position = Vector3(0.0, 1.04, -5.0)
	camera.look_at(Vector3(0.0, 0.88, 0.0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.45
		model.rotation_degrees.y = [-30.0, 42.0, -50.0, 55.0, -41.0, 35.0][i]
		model.jog(0.16 + i * 0.14, 1.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	for model in figures:
		if not _verify_rendered_skin(model._body.get_node("StreetTorso"), model._waist_rig, 0.004):
			return false
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-fitted-waist.png")) != OK:
		return _fail("Could not render the six fitted jacket hems in motion")
	print("GSA_OTA_RENDERED_WAIST_PASS")
	return true


func _capture_body_profiles(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1280, 480)
	camera.size = 1.98
	camera.position = Vector3(0, 1.05, -5)
	camera.look_at(Vector3(0, 0.92, 0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.76
		model.rotation_degrees.y = 19.0
		model.stride(0.0, 0.0, 0.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := view.get_texture().get_image()
	if result == null or result.is_empty() or result.save_png(_capture_dir.path_join("street-body-builds.png")) != OK:
		return _fail("Could not render the six body silhouettes in a matched pose")
	return true


func _capture_face_sculpt(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1440, 420)
	camera.size = 0.52
	camera.position = Vector3(0.0, 1.59, -5.0)
	camera.look_at(Vector3(0.0, 1.58, 0.0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.287
		model.rotation_degrees.y = [35.0, -45.0, 45.0, -39.0, 46.0, -38.0][i]
		model.stride(0.0, 0.0, 0.0)
		model.set_process(false)
		model._pose_eyelids(0.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-sculpted-faces.png")) != OK:
		return _fail("Could not render the tailored faces from three-quarter views")
	print("GSA_OTA_RENDERED_FACE_SHELL_PASS")
	return true


func _capture_lip_contours(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1200, 320)
	camera.size = 0.265
	camera.position = Vector3(0.0, 1.60, -5.0)
	camera.look_at(Vector3(0.0, 1.60, 0.0))
	for i in figures.size():
		figures[i].visible = i == 0 or i == 3 or i == 5
		figures[i].position.x = 0.32 if i == 0 else (-0.32 if i == 5 else 0.0)
		figures[i].rotation_degrees.y = -18.0 if i == 0 else (14.0 if i == 5 else 30.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-lip-contours.png")) != OK:
		return _fail("Could not render the distinct mouth contours")
	print("GSA_OTA_RENDERED_LIP_CONTOURS_PASS")
	return true


func _capture_ear_profiles(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1200, 320)
	camera.size = 0.26
	camera.position = Vector3(0.0, 1.60, -5.0)
	camera.look_at(Vector3(0.0, 1.60, 0.0))
	for i in figures.size():
		figures[i].visible = i == 0 or i == 2 or i == 3
		figures[i].position.x = 0.31 if i == 0 else (-0.31 if i == 3 else 0.0)
		figures[i].rotation_degrees.y = 75.0 if i == 0 else (-84.0 if i == 3 else -66.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-ear-profiles.png")) != OK:
		return _fail("Could not render ears in profile with a glasses temple")
	print("GSA_OTA_RENDERED_EAR_PROFILES_PASS")
	return true


func _capture_neckline(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1200, 390)
	camera.size = 0.45
	camera.position = Vector3(0.0, 1.47, -5.0)
	camera.look_at(Vector3(0.0, 1.47, 0.0))
	for i in figures.size():
		var model := figures[i]
		model.visible = i in [0, 1, 3, 5]
		var placement: float = [0.50, 0.18, 0.0, -0.18, 0.0, -0.50][i]
		var yaw: float = [0.0, -0.48, 0.0, 0.55, 0.0, -0.40][i]
		model.position.x = placement
		model.rotation_degrees.y = [0.0, -10.0, 0.0, 36.0, 0.0, -25.0][i]
		model.look_sideways(yaw)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var member := figures[3]
	if not _verify_rendered_skin(member._body.get_node("StreetNeck"), member._neck_rig, 0.023):
		return false
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-neckline.png")) != OK:
		return _fail("Could not render the fitted collar and turning neck")
	camera.position.y = 1.54
	camera.look_at(Vector3(0.0, 1.54, 0.0))
	for i in figures.size():
		figures[i].rotation_degrees.y = [153.0, -146.0, 0.0, -169.0, 0.0, 149.0][i]
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var rear := view.get_texture().get_image()
	if rear == null or rear.is_empty() or rear.save_png(_capture_dir.path_join("street-neckline-rear.png")) != OK:
		return _fail("Could not render the turning neck from behind")
	print("GSA_OTA_RENDERED_NECKLINE_PASS")
	return true


func _capture_shoulder_roll(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1200, 440)
	camera.size = 0.78
	camera.position = Vector3(0.0, 1.52, -5.0)
	camera.look_at(Vector3(0.0, 1.32, 0.0))
	for i in figures.size():
		var model := figures[i]
		model.visible = i in [0, 2, 3, 5]
		model.position.x = [0.79, 0.0, 0.26, -0.26, 0.0, -0.79][i]
		model.rotation_degrees.y = [-31.0, 0.0, 33.0, 141.0, 0.0, -42.0][i]
		if i == 5:
			model.seated_at_wheel(0.0, Vector3(-0.18, 1.29, -0.39), Vector3(0.18, 1.29, -0.39))
			model.position.y = 0.27
		elif i == 0:
			model.walk(0.19, 1.0)
		else:
			model.jog(0.23, 1.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var still := view.get_texture().get_image()
	if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-rounded-shoulders.png")) != OK:
		return _fail("Could not render the rounded shoulder contour in motion and at the wheel")
	print("GSA_OTA_RENDERED_ROUNDED_SHOULDERS_PASS")
	return true


func _capture_resident_gaits(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	view.size = Vector2i(1200, 440)
	camera.size = 1.91
	camera.position = Vector3(0.0, 1.22, -5.0)
	camera.look_at(Vector3(0.0, 0.91, 0.0))
	for phase in 2:
		for i in figures.size():
			var model := figures[i]
			model.visible = i != 0
			model.position = Vector3((3 - i) * 0.91, 0.0, 0.0)
			model.rotation_degrees.y = -66.0
			model.look_sideways(0.0)
			var stride_length := (0.90 + float(model.variant % 5) * 0.025) * model.scale.x
			model.walk(stride_length * (0.03 + float(phase) * 0.5), 1.0)
		for frame in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var still := view.get_texture().get_image()
		if still == null or still.is_empty() or still.save_png(_capture_dir.path_join("street-resident-gaits-%d.png" % phase)) != OK:
			return _fail("Could not render both phases of resident gait")
	print("GSA_OTA_RENDERED_RESIDENT_GAITS_PASS")
	return true


func _capture_head_angles(view: SubViewport, camera: Camera3D, figures: Array[StreetHuman]) -> bool:
	for i in figures.size():
		var model := figures[i]
		model.rotation_degrees.y = [61.0, -66.0, 73.0, -71.0, 78.0, -132.0][i]
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var profile := view.get_texture().get_image()
	if profile == null or profile.is_empty() or profile.save_png(_capture_dir.path_join("street-headwear-profiles.png")) != OK:
		return _fail("Could not render the cast's headwear from the side")
	for i in figures.size():
		figures[i].rotation_degrees.y = [145.0, -151.0, 145.0, -166.0, 151.0, -155.0][i]
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var rear := view.get_texture().get_image()
	if rear == null or rear.is_empty() or rear.save_png(_capture_dir.path_join("street-headwear-rear.png")) != OK:
		return _fail("Could not render the back of the cast's haircuts")

	view.size = Vector2i(960, 540)
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 64.0
	camera.position = Vector3(0, 1.57, -7.5)
	camera.look_at(Vector3(0, 0.97, 0))
	for i in figures.size():
		var model := figures[i]
		model.position.x = (2.5 - i) * 0.92
		model.rotation_degrees.y = [20.0, -26.0, 38.0, -35.0, 57.0, -145.0][i]
		model.stride(0.70 + i * 0.50, 0.65, 0.28)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var distance := view.get_texture().get_image()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	if distance == null or distance.is_empty() or distance.save_png(_capture_dir.path_join("street-cast-at-distance.png")) != OK:
		return _fail("Could not render the cast at street-camera distance")
	return true


func _capture_blink_poses(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1080, 400)
	camera.size = 0.24
	camera.position = Vector3(0, 1.623, -5)
	camera.look_at(Vector3(0, 1.623, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	for i in 3:
		var model := StreetHuman.new()
		model.position.x = (1.0 - i) * 0.213
		model.skin = Color("#ae8065")
		model.hair = Color("#382e28")
		stage.add_child(model)
		model.set_process(false)
		model._pose_eyelids([0.0, 0.55, 1.0][i])
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	stage.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-eyelid-poses.png")) != OK:
		return _fail("Could not render open, half-closed and closed eye poses")
	return true


func _capture_relaxed_hands(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1000, 560)
	camera.size = 0.34
	camera.position = Vector3(0, 0.87, -3.5)
	camera.look_at(Vector3(0, 0.87, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	for i in 2:
		var model := StreetHuman.new()
		model.variant = 0 if i == 0 else 2
		model.skin = Color("#ae8065") if i == 0 else Color("#825a4b")
		model.jacket = Color("#687457") if i == 0 else Color("#556b6b")
		model.rotation_degrees.y = -50.0 if i == 0 else 50.0
		stage.add_child(model)
		model.stride(0.0, 0.0, 0.0)
		model._bend_elbow(i, 0.20 if i == 0 else 0.37)
		var hand: MeshInstance3D = model._shoulders[i].get_node("ForearmAndHand")
		var sleeve: MeshInstance3D = model._shoulders[i].get_node("Sleeve")
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			part.visible = part == hand or part == sleeve
		var wrist := hand.to_global(Vector3(0, -0.513, -0.023))
		model.position += Vector3((0.5 - i) * 0.19 - wrist.x, 0.88 - wrist.y, 0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	stage.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-relaxed-hands.png")) != OK:
		return _fail("Could not render mirrored relaxed hands and cuffs")
	return true


func _capture_jog_turn(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1100, 540)
	camera.size = 2.00
	camera.position = Vector3(0, 1.20, -5)
	camera.look_at(Vector3(0, 0.91, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	for i in 3:
		var group := Node3D.new()
		group.position.x = (1.0 - i) * 0.99
		stage.add_child(group)
		var model := StreetHuman.new()
		model.surveyor = true
		group.add_child(model)
		model.rotation_degrees.y = 14.0
		model.jog(StreetHuman.JOG_CYCLE_METRES * 0.06, 1.0)
		var contact := model._ankles[0].global_transform
		model.position.x = -i * 0.077
		model.rotation_degrees.y += i * 19.0
		var stride := StreetHuman.JOG_CYCLE_METRES * 0.06 + i * 0.077
		model.jog(stride, 1.0)
		var drop := model.jog_support_drop(0, contact)
		if drop <= 0.056:
			model.jog(stride, 1.0, drop)
		if not model.hold_jog_shoe(0, contact):
			stage.queue_free()
			return _fail("Could not pose the rendered turn around its supporting shoe")
	var deck := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(20, 20)
	deck.mesh = floor_mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#535858")
	deck.material_override = paint
	stage.add_child(deck)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := view.get_texture().get_image()
	stage.queue_free()
	if frame == null or frame.is_empty() or frame.save_png(_capture_dir.path_join("street-jog-turn.png")) != OK:
		return _fail("Could not render the supported direction change")
	return true


func _capture_jog_poses(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1152, 540)
	camera.size = 1.98
	camera.position = Vector3(0, 1.08, -5)
	camera.look_at(Vector3(0, 0.91, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	for i in 4:
		var model := StreetHuman.new()
		model.surveyor = true
		model.position.x = (1.5 - i) * 0.86
		model.rotation_degrees.y = 72.0
		stage.add_child(model)
		model.jog(StreetHuman.JOG_CYCLE_METRES * [0.04, 0.20, 0.39, 0.54][i], 1.0)
	var floor_mesh := MeshInstance3D.new()
	var surface := PlaneMesh.new()
	surface.size = Vector2(20, 20)
	floor_mesh.mesh = surface
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#535858")
	floor_mesh.material_override = paint
	stage.add_child(floor_mesh)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	stage.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-surveyor-jog.png")) != OK:
		return _fail("Could not render the surveyor's full jog poses")
	return true


func _capture_idle_poses(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(960, 540)
	camera.size = 2.00
	camera.position = Vector3(0, 1.07, -5)
	camera.look_at(Vector3(0, 0.90, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	for i in 3:
		var model := StreetHuman.new()
		model.surveyor = true
		model.position.x = (1.0 - i) * 0.78
		model.rotation_degrees.y = 10.0
		stage.add_child(model)
		model.stride(0.0, 0.0, 0.0)
		model.rest([0.95, 2.55, 4.15][i], 1.0)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	stage.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-rest-poses.png")) != OK:
		return _fail("Could not render the standing weight-shift pose sequence")
	return true


func _capture_arm_cloth(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1152, 540)
	camera.size = 1.00
	camera.position = Vector3(0, 1.23, -5)
	camera.look_at(Vector3(0, 1.15, 0))
	var stage := Node3D.new()
	view.add_child(stage)
	var bent: Array[StreetHuman] = []
	for i in 4:
		var model := StreetHuman.new()
		model.variant = 0 if i < 2 else 2
		model.position.x = (1.5 - i) * 0.51
		model.rotation_degrees.y = -53.0
		stage.add_child(model)
		model.stride(0.0, 0.0, 0.0)
		if i % 2 == 1:
			model._shoulders[0].rotation.x = -0.55 if i == 1 else 0.55
		model._bend_elbow(0, 0.10 if i % 2 == 0 else 0.86)
		if i % 2 == 1:
			bent.append(model)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	for model in bent:
		var sleeve: MeshInstance3D = model._shoulders[0].get_node("Sleeve")
		var hand: MeshInstance3D = model._shoulders[0].get_node("ForearmAndHand")
		var sleeve_motion := 0.012 if model.outfit_id == "dock worker" else 0.05
		if not _verify_rendered_skin(sleeve, model._arm_rigs[0], sleeve_motion) or \
				not _verify_rendered_skin(hand, model._arm_rigs[0], 0.20):
			stage.queue_free()
			return false
	stage.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-sleeve-and-cuff.png")) != OK:
		return _fail("Could not render long and short sleeves with bent elbows")
	print("GSA_OTA_RENDERED_ARM_CLOTH_PASS")
	print("GSA_OTA_RENDERED_SHOULDER_SEAMS_PASS")
	return true


func _capture_foot_contacts(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1152, 540)
	camera.size = 1.32
	camera.position = Vector3(0, 0.74, -5)
	camera.look_at(Vector3(0, 0.59, 0))
	var shoe_stage := Node3D.new()
	view.add_child(shoe_stage)
	var bent_model: StreetHuman
	for i in 4:
		var model := StreetHuman.new()
		model.variant = 2
		model.position.x = (1.5 - i) * 0.66
		model.rotation_degrees.y = 64.0
		model.jacket = Color("#735049")
		model.trousers = Color("#424950")
		shoe_stage.add_child(model)
		model.walk(float(i) * 0.95 * 0.125, 1.0)
		if i == 3:
			bent_model = model
	var stage_floor := MeshInstance3D.new()
	var floor_plane := PlaneMesh.new()
	floor_plane.size = Vector2(20, 20)
	stage_floor.mesh = floor_plane
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#535858")
	stage_floor.material_override = paint
	shoe_stage.add_child(stage_floor)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var leg: MeshInstance3D = bent_model._hips[0].get_node("TrouserCloth")
	var valid_pose := _verify_rendered_skin(leg, bent_model._trouser_rigs[0], 0.13)
	shoe_stage.queue_free()
	if not valid_pose:
		return false
	print("GSA_OTA_RENDERED_KNEE_CLOTH_PASS")
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-plant-and-swing.png")) != OK:
		return _fail("Could not render stance and swing phases")
	return true


func _verify_resident_stature() -> bool:
	var residents := current_scene.get_node("Pedestrians").get_children()
	if residents.size() != 5:
		return _fail("Height contrast must come from the existing cast")
	for resident: Pedestrian in residents:
		var scale := resident._avatar.scale
		if not scale.is_equal_approx(Vector3.ONE * scale.y):
			return _fail("Nonuniform resident scale twists the planted shoe targets")
	var commuter := (residents[1] as Pedestrian)._avatar
	var dock := (residents[2] as Pedestrian)._avatar
	var low := commuter.scale.y * 1.68
	var high := dock.scale.y * 1.68
	if commuter.outfit_id != "crossbody commuter" or dock.outfit_id != "dock worker" or \
			high - low < 0.215 or high - low > 0.235:
		return _fail("The short commuter and tall dock resident should show clearly different statures")
	print("Resident scale contrast: %.1f mm across the same rig span." % ((high - low) * 1000.0))
	print("GSA_OTA_RESIDENT_STATURE_PASS")
	return true


func _verify_foot_contacts() -> bool:
	var max_slide := 0.0
	var max_ground_gap := 0.0
	var max_clearance := 0.0
	var intervals := 0
	var release_heel_rise := INF
	var approach_toe_rise := INF
	var release_samples := 0
	var approach_samples := 0
	var normalized_clearances := PackedFloat32Array()
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		var model := actor._avatar
		var individual_clearance := 0.0
		for index in actor._legs.size():
			var leg := actor._legs[index]
			var return_offset := leg.starts_at
			var previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
			var previous_stance := [false, false]
			for frame in 121:
				var onwards := minf(3.0, leg.length * 0.27) + float(frame) * 0.019
				actor._sample_pose(return_offset + actor._time_at_distance(leg, onwards))
				for side in 2:
					var phase := fposmod(model.route_gait(onwards, leg.length).x + side * 0.5, 1.0)
					var ankle := model._ankles[side]
					var sole := ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
					var toe_gap := ankle.to_global(Vector3(0, -StreetHuman.SOLE_HEIGHT, -0.183)).y - actor.global_position.y
					var heel_gap := ankle.to_global(Vector3(0, -StreetHuman.SOLE_HEIGHT, 0.069)).y - actor.global_position.y
					var in_stance := phase < StreetHuman.STANCE_FRACTION - 0.001
					if in_stance:
						max_ground_gap = maxf(max_ground_gap, maxf(absf(toe_gap), absf(heel_gap)))
						if previous_stance[side]:
							max_slide = maxf(max_slide, sole.distance_to(previous[side]))
							intervals += 1
					else:
						var clearance := minf(toe_gap, heel_gap)
						max_clearance = maxf(max_clearance, clearance)
						var swing := inverse_lerp(StreetHuman.STANCE_FRACTION, 1.0, phase)
						# Isolate the two opposite swing pitches on ordinary long legs,
						# rather than accepting a larger vertical lift with a flat shoe.
						if swing >= 0.22 and swing <= 0.28:
							release_heel_rise = minf(release_heel_rise, (heel_gap - toe_gap) / model.scale.y)
							release_samples += 1
						elif swing >= 0.72 and swing <= 0.78:
							approach_toe_rise = minf(approach_toe_rise, (toe_gap - heel_gap) / model.scale.y)
							approach_samples += 1
						individual_clearance = maxf(individual_clearance, clearance / model.scale.y)
					if minf(toe_gap, heel_gap) < -0.003:
						return _fail("A pedestrian's shoe passed through the sidewalk")
					previous[side] = sole
					previous_stance[side] = in_stance
		normalized_clearances.append(individual_clearance)
		actor._sample_pose(actor._elapsed)
	if intervals < 800 or max_slide > 0.001 or max_ground_gap > 0.001 or max_clearance < 0.085:
		return _fail("Sidewalk gait measured %.5f m slide, %.5f m ground gap, %.5f m swing over %d pairs" %
			[max_slide, max_ground_gap, max_clearance, intervals])
	if normalized_clearances.size() != 5 or normalized_clearances[2] - normalized_clearances[0] < 0.023:
		return _fail("Older resident and dock worker need visibly distinct swing while planted stance stays fixed")
	print("Resident swing style: older resident %.1f mm, dock worker %.1f mm at the same scale." %
		[normalized_clearances[0] * 1000.0, normalized_clearances[2] * 1000.0])
	print("Resident swing pitch: trailing heel rises %.1f mm; approaching toe rises %.1f mm." %
		[release_heel_rise * 1000.0, approach_toe_rise * 1000.0])
	if release_samples < 12 or approach_samples < 12 or release_heel_rise < 0.020 or approach_toe_rise < 0.020:
		return _fail("Resident feet need to trail toes down after release and lift toes ahead of landing")
	print("GSA_OTA_RESIDENT_SWING_PITCH_PASS")
	print("GSA_OTA_RESIDENT_SWING_STYLE_PASS")
	print("GSA_OTA_PLANTED_FOOTFALLS_PASS")
	print("Sidewalk stance slide %.5f m, ground gap %.5f m, swing clearance %.3f m over %d stance pairs" %
		[max_slide, max_ground_gap, max_clearance, intervals])
	return true


func _verify_resident_head_balance() -> bool:
	var group := current_scene.get_node("Pedestrians")
	for variant in [0, 2]:
		var resident := group.get_child(variant) as Pedestrian
		var model := resident._avatar
		var leg := resident._legs[0]
		var sum_head := 0.0
		var sum_chest := 0.0
		var neutral_yaw := model._head_pivot.rotation.y
		for sample in 32:
			var at := lerpf(0.23, 0.77, float(sample) / 31.0)
			resident._sample_pose(leg.starts_at + leg.travel_time * at)
			if absf(model._head_pivot.rotation.y - neutral_yaw) > 0.0001:
				resident._sample_pose(resident._elapsed, resident._yield_rate)
				return _fail("Walking head balance altered the resident’s gaze direction.")
			var heading := (resident.global_basis.inverse() * model._head_pivot.global_basis).orthonormalized()
			sum_head += pow(heading.get_euler().z, 2.0)
			sum_chest += pow(model._body.rotation.z, 2.0)
		resident._sample_pose(resident._elapsed, resident._yield_rate)
		if sum_chest < 0.010:
			return _fail("Head balance was not tested on regular chest weight transfers.")
		var ratio := sqrt(sum_head / sum_chest)
		if ratio < 0.15 or ratio > 0.60:
			return _fail("The resident’s head did not partly counterbalance the walking chest.")
		print("Walking head balance %s: %.3f of chest roll." % [model.outfit_id, ratio])
	print("GSA_OTA_RESIDENT_HEAD_BALANCE_PASS")
	return true


func _verify_resident_cadence() -> bool:
	var rates: Array[float] = []
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		var leg = actor._legs[0]
		for candidate in actor._legs:
			if candidate.length > leg.length:
				leg = candidate
		var distance: float = leg.length * 0.42
		var avatar := actor._avatar
		var gait := avatar.route_gait(distance, leg.length)
		var world_stride := gait.z * avatar.scale.y
		var seconds := actor._time_at_distance(leg, distance + world_stride) - actor._time_at_distance(leg, distance)
		if not is_finite(seconds) or seconds <= 0.0:
			return _fail("Missing complete resident stride in the steady part of the route")
		var cadence := 120.0 / seconds
		rates.append(cadence)
		print("Resident cadence %s: %.1f steps/min over %.3f m cycles at %.2f m/s." %
			[avatar.outfit_id, cadence, world_stride, actor.pace])
	if rates.size() != 5 or rates.max() > 166.0 or rates.min() < 106.0 or rates.max() - rates.min() < 30.0:
		return _fail("Resident cadence outside the tuned spread: %s" % [rates])
	print("GSA_OTA_NATURAL_RESIDENT_CADENCE_PASS")
	return true


func _verify_swing_boundaries() -> bool:
	var worst_step := 0.0
	var worst_substep := 0.0
	var samples := 0
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		var model := actor._avatar
		for index in actor._legs.size():
			var leg := actor._legs[index]
			var probe := minf(5.0, leg.length * 0.35)
			var gait := model.route_gait(probe, leg.length)
			var stride := gait.z * model.scale.x
			var return_offset := leg.starts_at
			for side in 2:
				var cycle := gait.x + float(side) * 0.5
				var cycle_start := probe + (ceilf(cycle) - cycle) * stride
				for boundary: float in [StreetHuman.STANCE_FRACTION, 1.0]:
					var time_at := return_offset + actor._time_at_distance(leg, cycle_start + boundary * stride)
					var lift_off := boundary < 1.0
					var swing_side := 1.0 if lift_off else -1.0
					var ankle := model._ankles[side]
					var direction := leg.start.direction_to(leg.finish)
					actor._sample_pose(time_at)
					var at_contact := ankle.global_position
					actor._sample_pose(time_at - swing_side / 60.0)
					var plant_shift := absf((ankle.global_position - at_contact).dot(direction))
					actor._sample_pose(time_at + swing_side / 60.0)
					var swing_step := (ankle.global_position - at_contact).dot(direction) * swing_side
					var rise := ankle.global_position.y - at_contact.y
					actor._sample_pose(time_at + swing_side / 600.0)
					var substep := (ankle.global_position - at_contact).dot(direction) * swing_side
					if plant_shift > 0.001 or swing_step > 0.010 or swing_step < 0.002 or \
						substep > 0.0002 or substep < -0.00002 or rise < 0.001:
						return _fail("Shoe snapped into or out of stance: %s, leg %d, side %d, lift-off %s, " %
							[model.outfit_id, index, side, lift_off] +
							"plant %.3f, swing %.3f, substep %.3f, rise %.3f mm" %
							[plant_shift * 1000.0, swing_step * 1000.0, substep * 1000.0, rise * 1000.0])
					worst_step = maxf(worst_step, swing_step)
					worst_substep = maxf(worst_substep, substep)
					samples += 1
		actor._sample_pose(actor._elapsed)
	if samples != 48:
		return _fail("Shoe boundary audit lost a resident, direction, foot or stance transition")
	print("Shoe swing starts and finishes smoothly (%d contacts): max %.2f mm / 60 Hz frame, %.3f mm / tenth-frame." %
		[samples, worst_step * 1000.0, worst_substep * 1000.0])
	print("GSA_OTA_SMOOTH_SWING_BOUNDARIES_PASS")
	return true


# Check the start and stop strips separately from the steady walk and
# the in-place turn; a good nominal stride can still skate at a ramp.
func _verify_ramp_footfalls() -> bool:
	var drift := 0.0
	var join := 0.0
	var contacts := 0
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		var model := actor._avatar
		for index in actor._legs.size():
			var leg := actor._legs[index]
			var offset := leg.starts_at
			for settling in [false, true]:
				var start := leg.travel_time - leg.ease_time if settling else 0.0
				var planted_before: Array[bool] = [false, false]
				var previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
				for step in range(1, 65):
					var elapsed := start + leg.ease_time * float(step) / 65.0
					actor._sample_pose(offset + elapsed)
					var walked := actor.position.distance_to(leg.start)
					var cycle := model.route_gait(walked, leg.length).x
					var full_sole := false
					for side in 2:
						var ankle := model._ankles[side]
						var sole := ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
						var toe := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183)).y - actor.global_position.y
						var heel := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069)).y - actor.global_position.y
						var sole_grounded := maxf(absf(toe), absf(heel)) < 0.001
						full_sole = full_sole or sole_grounded
						var fraction := fposmod(cycle + 0.5 * side, 1.0)
						var planted := fraction > 0.004 and fraction < StreetHuman.STANCE_FRACTION - 0.004
						if minf(toe, heel) < -0.001 or (planted and not sole_grounded):
							return _fail("A ramp step lost the sidewalk: " + model.outfit_id)
						if planted and planted_before[side]:
							drift = maxf(drift, sole.distance_to(previous[side]))
							contacts += 1
						previous[side] = sole
						planted_before[side] = planted
					if not full_sole:
						return _fail("Both feet left the sidewalk on a walking ramp: " + model.outfit_id)
				var at := offset + (leg.travel_time if settling else 0.0)
				actor._sample_pose(at - 0.001)
				var left := model._ankles[0].global_position
				var right := model._ankles[1].global_position
				actor._sample_pose(at + 0.001)
				join = maxf(join, maxf(left.distance_to(model._ankles[0].global_position),
					right.distance_to(model._ankles[1].global_position)))
		actor._sample_pose(actor._elapsed)
	if contacts < 1000 or drift > 0.001 or join > 0.002:
		return _fail("Walking ramp measured %.3f mm stance drift and %.3f mm at the turn join over %d pairs" %
			[drift * 1000.0, join * 1000.0, contacts])
	print("Walking ramp: %.3f mm planted drift and %.3f mm at the turn join over %d stance pairs." %
		[drift * 1000.0, join * 1000.0, contacts])
	print("GSA_OTA_PLANTED_RAMP_FOOTFALLS_PASS")
	return true


func _verify_planted_endpoint_turns() -> bool:
	var maximum_slide := 0.0
	var smallest_lift := INF
	var measured := 0
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		for index in actor._legs.size():
			var leg := actor._legs[index]
			var begins := leg.starts_at + leg.travel_time
			var first := (actor.variant + index) % 2
			for stage in 3:
				var airborne := 1 - first if stage == 1 else first
				var support := 1 - airborne
				var max_clearance := 0.0
				var contact := PackedVector3Array()
				for frame in range(1, 41):
					var turn_phase := (stage + float(frame) / 41.0) / 3.0
					actor._sample_pose(begins + turn_phase * leg.turn_time)
					var feet := [actor._avatar._ankles[support], actor._avatar._ankles[airborne]]
					for i in 2:
						var ankle: Node3D = feet[i]
						var toe := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183))
						var heel := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069))
						var ground := actor.global_position.y
						var lowest := minf(toe.y, heel.y) - ground
						if lowest < -0.001:
							return _fail("A turning foot penetrated the sidewalk")
						if i == 0:
							if maxf(absf(toe.y - ground), absf(heel.y - ground)) > 0.001:
								return _fail("A turning character did not plant a full sole")
							if contact.is_empty():
								contact = PackedVector3Array([toe, heel])
							else:
								maximum_slide = maxf(maximum_slide, maxf(toe.distance_to(contact[0]), heel.distance_to(contact[1])))
								measured += 1
						else:
							max_clearance = maxf(max_clearance, lowest)
				smallest_lift = minf(smallest_lift, max_clearance)
		actor._sample_pose(actor._elapsed)
	if measured != 1404 or maximum_slide > 0.001 or smallest_lift < 0.056:
		return _fail("Pedestrian endpoint turn moved support %.4f m; weakest swing cleared %.3f m over %d samples" %
			[maximum_slide, smallest_lift, measured])
	print("Pedestrian endpoint turns: %.5f m supporting foot drift, at least %.3f m swing lift over %d checks" %
		[maximum_slide, smallest_lift, measured])
	print("GSA_OTA_PLANTED_ENDPOINT_TURNS_PASS")
	return true


func _verify_work_jacket_return_gaze() -> bool:
	var actor := current_scene.get_node("Pedestrians").get_child(0) as Pedestrian
	if actor._avatar.outfit_id != "work jacket":
		return _fail("The work-jacket turnaround lost its authored resident")
	var prior := actor._elapsed
	for leg in actor._legs:
		var begins := leg.starts_at + leg.travel_time
		var direction := signf(leg.turn_angle)
		actor._elapsed = begins - 0.35
		var eyes := actor._corner_look() * direction
		actor._elapsed = begins - 0.12
		var head := actor._corner_look() * direction
		actor._elapsed = begins + 0.60 * leg.turn_time
		var retired := actor._corner_look()
		actor._elapsed = prior
		if not is_zero_approx(eyes.x) or eyes.y < 0.02 or head.x < 0.18 or head.y <= head.x \
				or not retired.is_zero_approx():
			return _fail("The resident did not look into the returning path before turning, then settle")
	print("GSA_OTA_WORK_JACKET_RETURN_GAZE_PASS")
	var avatar := actor._avatar
	for leg in actor._legs:
		var begins := leg.starts_at + leg.travel_time
		var direction := signf(leg.turn_angle)
		actor._sample_pose(begins)
		var left := avatar._ankles[0].global_transform
		var right := avatar._ankles[1].global_transform
		var neck := avatar._head_pivot.global_transform
		var chest := avatar._body.global_transform
		var left_hand := avatar.wheel_palm_position(0)
		var right_hand := avatar.wheel_palm_position(1)
		avatar.display_work_jacket_turn_release(0.5, direction, 1.0)
		var motion := right_hand.distance_to(avatar.wheel_palm_position(1))
		if motion < 0.035 or motion > 0.22 \
				or not left.is_equal_approx(avatar._ankles[0].global_transform) \
				or not right.is_equal_approx(avatar._ankles[1].global_transform) \
				or not neck.is_equal_approx(avatar._head_pivot.global_transform) \
				or not chest.is_equal_approx(avatar._body.global_transform) \
				or not left_hand.is_equal_approx(avatar.wheel_palm_position(0)):
			actor._sample_pose(prior)
			return _fail("Turn release should move only the right sleeve and wrist")
		actor._sample_pose(begins)
		if not right_hand.is_equal_approx(avatar.wheel_palm_position(1)):
			actor._sample_pose(prior)
			return _fail("The work sleeve did not settle at the next stance")
	actor._sample_pose(prior)
	print("GSA_OTA_WORK_JACKET_TURN_RELEASE_PASS")
	return true


func _verify_quilted_turn_gaze() -> bool:
	var resident := current_scene.get_node("Pedestrians").get_child(4) as Pedestrian
	if resident._avatar.outfit_id != "quilted vest":
		return _fail("The quilted turnaround lost its authored resident")
	var prior := resident._elapsed
	for leg in resident._legs:
		var begins := leg.starts_at + leg.travel_time
		var direction := signf(leg.turn_angle)
		resident._elapsed = begins - 0.22
		var approach := resident._corner_look()
		resident._elapsed = begins - 0.08
		var early := resident._corner_look() * direction
		resident._elapsed = begins + 0.24 * leg.turn_time
		var step := resident._corner_look() * direction
		resident._elapsed = begins + 0.66 * leg.turn_time
		var release := resident._corner_look()
		resident._elapsed = prior
		if not approach.is_zero_approx() or not is_zero_approx(early.x) or early.y < 0.10 \
				or step.x < 0.25 or step.y <= step.x or not release.is_zero_approx():
			return _fail("The quilted resident did not check the returning path between the approach and late turn")
	print("GSA_OTA_QUILTED_ENDPOINT_GAZE_PASS")
	return true


func _verify_turn_balance() -> bool:
	var smallest_shift := INF
	var largest_shift := 0.0
	var transfers := 0
	for actor: Pedestrian in current_scene.get_node("Pedestrians").get_children():
		var model := actor._avatar
		for index in actor._legs.size():
			var leg := actor._legs[index]
			var begins := leg.starts_at + leg.travel_time
			var first := (actor.variant + index) % 2
			for stage in 3:
				var support := first if stage == 1 else 1 - first
				actor._sample_pose(begins + (stage + 0.5) * leg.turn_time / 3.0)
				var arm_counter := model._shoulders[support].rotation.x - model._shoulders[1 - support].rotation.x
				var planted_elbow := model._arm_rigs[support].get_bone_pose_rotation(1).get_angle()
				var swing_elbow := model._arm_rigs[1 - support].get_bone_pose_rotation(1).get_angle()
				if arm_counter > -0.30 or planted_elbow - swing_elbow < 0.16:
					return _fail("The arms did not trade counterbalance with the supporting foot")
				if model.outfit_id == "dock worker":
					var free := 1 - support
					var home := model._shoulder_rest[free].basis.orthonormalized().get_euler().y
					var planted_home := model._shoulder_rest[support].basis.orthonormalized().get_euler().y
					var yaw := model._shoulders[free].rotation.y - home
					if yaw * (1.0 if free == 1 else -1.0) < 0.085 \
							or absf(model._shoulders[support].rotation.y - planted_home) > 0.00001:
						return _fail("Only the dock worker’s unloaded arm should turn outward")
				var ankle := model.to_local(model._ankles[support].global_position)
				var chest := model._body.transform * Vector3(0.0, 1.34, 0.0)
				var shift := Vector2(chest.x, chest.z)
				var toward := Vector2(ankle.x, ankle.z).normalized()
				var advance := shift.dot(toward)
				if advance < 0.025 or shift.length() > 0.080:
					return _fail("The chest did not transfer weight over the planted shoe")
				smallest_shift = minf(smallest_shift, advance)
				largest_shift = maxf(largest_shift, advance)
				transfers += 1
			for handover in [1.0 / 3.0, 2.0 / 3.0]:
				actor._sample_pose(begins + (handover - 0.001) * leg.turn_time)
				var prior: Array[Vector3] = [model._shoulders[0].rotation, model._shoulders[1].rotation]
				actor._sample_pose(begins + (handover + 0.001) * leg.turn_time)
				for side in 2:
					if absf(model._shoulders[side].rotation.x - prior[side].x) > 0.013:
						return _fail("The counterbalancing arms snapped at a two-foot handover")
					if model.outfit_id == "dock worker" and absf(model._shoulders[side].rotation.y - prior[side].y) > 0.013:
						return _fail("The dock worker’s free-arm yaw snapped at a two-foot handover")
		actor._sample_pose(actor._elapsed)
	if transfers != 36:
		return _fail("Missed a pedestrian turn in the weight transfer check")
	print("Chest shifted %.3f–%.3f m toward the support shoe across %d transfers." %
		[smallest_shift, largest_shift, transfers])
	print("GSA_OTA_TURN_BALANCE_PASS")
	return true


func _capture_turn_poses(view: SubViewport, camera: Camera3D) -> bool:
	view.size = Vector2i(1360, 540)
	camera.size = 2.04
	camera.position = Vector3(0, 1.12, -5)
	camera.look_at(Vector3(0, 0.875, 0))
	var slab := MeshInstance3D.new()
	var ground := BoxMesh.new()
	ground.size = Vector3(5.3, 0.04, 3.0)
	slab.mesh = ground
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#79776d")
	slab.material_override = paint
	slab.position.y = -0.02
	view.add_child(slab)
	for i in 5:
		var actor := Pedestrian.new()
		var lane := (2.0 - i) * 0.89
		actor.start = Vector3(lane, 0, 4.0)
		actor.finish = Vector3(lane, 0, 0)
		actor.variant = 2
		actor.jacket = Color("#735049")
		view.add_child(actor)
		actor.set_process(false)
		var at: float = [actor._legs[0].travel_time - 0.24,
			actor._legs[0].travel_time + actor._legs[0].turn_time * 0.15,
			actor._legs[0].travel_time + actor._legs[0].turn_time * 0.50,
			actor._legs[0].travel_time + actor._legs[0].turn_time * 0.84,
			actor._legs[0].travel_time + actor._legs[0].turn_time + 0.24][i]
		actor._sample_pose(at)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-pedestrian-turn.png")) != OK:
		return _fail("Could not render the pedestrian turn poses")
	print("GSA_OTA_RENDERED_ENDPOINT_TURNS_PASS")
	return true


func _verify_oficina_clearance(resident: Pedestrian) -> bool:
	# Measure the actual skinned silhouette against the deepest ground-floor
	# trim, not just the solid wall, and keep both shoes on the sidewalk.
	var sidewalk: MeshInstance3D = current_scene.get_node("BlockSidewalk")
	var curb := (sidewalk.global_transform * sidewalk.get_aabb()).position.x
	var facade: Array[AABB] = []
	var poles: Array[AABB] = []
	for item in current_scene.get_children():
		if item is MeshInstance3D and item.mesh is BoxMesh and \
				is_equal_approx(item.mesh.size.y, 5.5) and absf(item.position.x - resident.position.x) < 0.5:
			poles.append(item.global_transform * item.get_aabb())
		elif item is Node3D and is_equal_approx(item.position.x, -7.2) and item.rotation.y < -1.0:
			for detail in item.get_children():
				if detail is MeshInstance3D:
					var bounds: AABB = detail.global_transform * detail.get_aabb()
					if bounds.position.y < 1.84 and bounds.end.y > 0.06:
						facade.append(bounds)
	if facade.is_empty() or poles.size() != 2:
		return _fail("Could not measure Oficina trim and sidewalk posts")
	var margins := Vector3(INF, INF, INF)
	var half := resident._legs[0].travel_time + resident._legs[0].turn_time
	for direction in 2:
		for frame in 80:
			var local_time := float(frame) / 64.0 * resident._legs[0].travel_time if frame < 64 else \
				resident._legs[0].travel_time + (float(frame) - 64.0) / 16.0 * resident._legs[0].turn_time
			resident._sample_pose(direction * half + local_time)
			for part: MeshInstance3D in resident._avatar.find_children("*", "MeshInstance3D", true, false):
				var arrays := part.mesh.surface_get_arrays(0)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if part.skin != null else PackedFloat32Array()
				var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if part.skin != null else PackedInt32Array()
				var transforms: Array[Transform3D] = []
				if part.skin != null:
					var rig: Skeleton3D = part.get_node(part.skeleton)
					for i in part.skin.get_bind_count():
						transforms.append(part.global_transform * rig.get_bone_global_pose(i) * part.skin.get_bind_pose(i))
				for i in vertices.size():
					var point := Vector3.ZERO
					if transforms.is_empty():
						point = part.to_global(vertices[i])
					else:
						for slot in range(i * 4, i * 4 + 4):
							if weights[slot] > 0.0:
								point += (transforms[bones[slot]] * vertices[i]) * weights[slot]
					for detail in facade:
						var dz := maxf(detail.position.z - point.z, point.z - detail.end.z)
						var dy := maxf(detail.position.y - point.y, point.y - detail.end.y)
						margins.x = minf(margins.x, maxf(detail.position.x - point.x, maxf(dy, dz)))
					if String(part.name) == "StreetShoe":
						margins.y = minf(margins.y, point.x - curb)
					for pole in poles:
						# Bounding intervals give a conservative post clearance.
						var dx := maxf(pole.position.x - point.x, point.x - pole.end.x)
						var dz := maxf(pole.position.z - point.z, point.z - pole.end.z)
						margins.z = minf(margins.z, maxf(dx, dz))
	resident._sample_pose(resident._elapsed)
	print("Oficina clearance: %.3f m facade, %.3f m shoe-to-curb, %.3f m posts" % [margins.x, margins.y, margins.z])
	if margins.x < 0.035 or margins.y < 0.017 or margins.z < 0.28:
		return _fail("The Oficina walker clips trim, steps off the pavement, or turns into a post")
	print("GSA_OTA_OFICINA_SIDEWALK_CLEARANCE_PASS")
	return true


func _verify_corner_clearance(resident: Pedestrian) -> bool:
	var pavement: MeshInstance3D = current_scene.get_node("BlockSidewalk")
	var bounds := pavement.global_transform * pavement.get_aabb()
	var margin := INF
	var corners := 0
	for leg in resident._legs:
		if absf(leg.turn_angle) > PI * 0.75:
			continue
		if not is_equal_approx(leg.turn_angle, PI * (0.5 if corners == 0 else -0.5)):
			return _fail("The north corner must be traversed in opposite directions")
		corners += 1
		for frame in 91:
			var time := leg.starts_at + leg.travel_time - 0.30 + float(frame) / 90.0 * (leg.turn_time + 0.60)
			resident._sample_pose(time)
			for shoe: Node3D in resident._avatar._ankles:
				for depth: float in [-0.183, 0.069]:
					for side: float in [-0.075, 0.075]:
						var sole := shoe.to_global(Vector3(side, -StreetHuman.SOLE_HEIGHT, depth))
						margin = minf(margin, minf(bounds.end.x - sole.x, sole.z - bounds.position.z))
	resident._sample_pose(resident._elapsed)
	if corners != 2 or margin < 0.25:
		return _fail("North corner did not keep both shoes away from the road")
	print("North corner: both directions kept shoe edges at least %.2f m inside the curb." % margin)
	print("GSA_OTA_RESIDENT_CORNER_CLEARANCE_PASS")
	return true


func _verify_corner_progress(resident: Pedestrian) -> bool:
	# Measure the actual animated body in both directions, not a path-length
	# estimate. The original stationary pivot would cover zero metres.
	for index in [0, 2]:
		var leg := resident._legs[index]
		var begins := leg.starts_at + leg.travel_time
		var ends := begins + leg.turn_time
		var sample := 1.0 / 240.0
		var root_before := Vector3.ZERO
		var arc_metres := 0.0
		var slow := 0.0
		var longest_slow := 0.0
		for frame in int((1.04 + leg.turn_time) / sample):
			var clock := begins - 0.52 + frame * sample
			resident._sample_pose(clock)
			var root_now := resident.global_position
			if frame > 0:
				var advance := root_now.distance_to(root_before)
				slow = slow + sample if advance / sample < 0.5 else 0.0
				longest_slow = maxf(longest_slow, slow)
				if clock >= begins + sample and clock <= ends:
					arc_metres += advance
			root_before = root_now
		if arc_metres < 0.72 or longest_slow > 0.50:
			return _fail("Resident stood on a sidewalk waypoint instead of walking through the bend")
		print("North corner leg %d: %.3f m during the turn, %.3f s longest below 0.5 m/s." %
			[index, arc_metres, longest_slow])
	resident._sample_pose(resident._elapsed)
	print("GSA_OTA_RESIDENT_CORNER_PROGRESS_PASS")
	return true


func _verify_pedestrian_turn(pedestrian: Pedestrian) -> bool:
	var travel := pedestrian._legs[0].travel_time
	var turn := pedestrian._legs[0].turn_time
	var epsilon := 0.025
	pedestrian._sample_pose(travel - 2.0 * epsilon)
	var early := pedestrian.position
	pedestrian._sample_pose(travel - epsilon)
	var approach := pedestrian.position
	if early.distance_to(approach) >= pedestrian.pace * epsilon * 0.5:
		return _fail("Pedestrians did not slow down before reaching the end of the sidewalk")
	var yaw := pedestrian.rotation.y
	pedestrian._sample_pose(travel + turn * 0.5)
	if not pedestrian.position.is_equal_approx(pedestrian.finish) or \
			absf(absf(angle_difference(yaw, pedestrian.rotation.y)) - PI / 2.0) > 0.001:
		return _fail("Pedestrian slid or snapped when halfway through the turn")
	pedestrian._sample_pose(travel + turn + 0.50)
	if pedestrian.position.distance_to(pedestrian.finish) <= 0.15 or \
			absf(absf(angle_difference(yaw, pedestrian.rotation.y)) - PI) > 0.001:
		return _fail("Pedestrian did not walk back from the endpoint after turning")
	pedestrian._sample_pose(2.0 * travel + turn * 1.5)
	if not pedestrian.position.is_equal_approx(pedestrian.start):
		return _fail("The return turn strayed from its sidewalk endpoint")
	pedestrian._sample_pose(pedestrian._elapsed)
	print("GSA_OTA_PEDESTRIAN_TURN_PASS")
	return true


func _verify_pedestrian_glance(resident: Pedestrian, walker: CharacterBody3D) -> bool:
	if resident.attention_target != walker:
		return _fail("Street pedestrians cannot see the on-foot player")
	var fixture := Node3D.new()
	current_scene.add_child(fixture)
	var actor := Pedestrian.new()
	actor.start = Vector3(39, 0.06, 19)
	actor.finish = Vector3(39, 0.06, 12)
	actor.variant = 2
	var target := CharacterBody3D.new()
	fixture.add_child(target)
	actor.attention_target = target
	fixture.add_child(actor)
	actor.set_process(false)
	var sample_at := 1.70
	actor._sample_pose(sample_at)
	var place := actor.position
	var facing := actor.rotation.y
	var avatar := actor._avatar
	var shoulders_before := avatar._body.rotation.y
	var soles: Array[Transform3D] = [avatar._ankles[0].global_transform, avatar._ankles[1].global_transform]
	var beside := place + Vector3(1.8, 0.9, -1.3)
	target.position = beside
	var obstacle := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var wall := BoxShape3D.new()
	wall.size = Vector3(0.20, 3, 2)
	collider.shape = wall
	obstacle.add_child(collider)
	fixture.add_child(obstacle)
	obstacle.position = place.lerp(beside, 0.5)
	for frame in 24:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw) or not is_zero_approx(actor._eye_yaw) or actor._notice_expression != 0.0 or actor._glance_chest != 0.0:
		return _fail("A pedestrian reacted to the surveyor through a wall")
	obstacle.queue_free()
	for frame in 4:
		await physics_frame
	if actor._eye_yaw >= -0.19 or absf(actor._eye_yaw) <= absf(actor._glance_yaw):
		return _fail("The eyes did not acquire the surveyor before the head")
	if not is_zero_approx(actor._glance_chest):
		return _fail("A pedestrian turned its chest before the eyes acquired the surveyor")
	for frame in 14:
		await physics_frame
	if actor._glance_yaw > -0.40 or actor._glance_yaw < -Pedestrian.GLANCE_LIMIT:
		return _fail("The pedestrian did not turn its head toward the visible player")
	if actor._notice_expression < 0.80 or actor._avatar._brow_steps[1] <= actor._avatar._brow_steps[0]:
		return _fail("A visible close pedestrian encounter produced no asymmetric brow response")
	actor._sample_pose(sample_at)
	var chest_turn := avatar._body.rotation.y - shoulders_before
	if chest_turn > -0.07 or absf(chest_turn) > Pedestrian.GLANCE_CHEST_LIMIT + 0.0001:
		return _fail("A visible passerby did not produce a small delayed shoulder turn")
	for side in 2:
		if not soles[side].is_equal_approx(avatar._ankles[side].global_transform):
			return _fail("A shoulder glance moved a shoe off its route pose")
	var glance_yaw := actor._glance_yaw
	for frame in 120:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw) or not is_zero_approx(actor._eye_yaw) or actor._notice_expression != 0.0:
		return _fail("A pedestrian kept staring or raising its brow at the same surveyor")
	actor._sample_pose(sample_at)
	if not is_equal_approx(avatar._body.rotation.y, shoulders_before):
		return _fail("The chest did not return to its original walking pose")
	target.position = place + Vector3(0, 0.90, 1.8)
	for frame in 15:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw):
		return _fail("A pedestrian looked behind itself")
	target.position = place + Vector3(-5, 0.90, -4)
	for frame in 15:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw):
		return _fail("A pedestrian reacted to a faraway surveyor")
	target.hide()
	target.position = beside
	for frame in 15:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw):
		return _fail("A pedestrian reacted while the surveyor was riding")
	target.show()
	target.position = place + Vector3(-1.8, 0.90, -1.3)
	for frame in 18:
		await physics_frame
	if actor._glance_yaw < 0.40 or actor._glance_yaw > Pedestrian.GLANCE_LIMIT:
		return _fail("A pedestrian did not rearm or looked away from a player on the other side")
	var head: Node3D = actor._avatar.find_child("CharacterHead", true, false)
	if not is_equal_approx(head.rotation.y, actor._glance_yaw - avatar.applied_glance_chest) or actor.position != place or actor.rotation.y != facing:
		return _fail("The glance did not animate the head independently of the route")
	if actor._eye_yaw <= 0.18:
		return _fail("A pedestrian's eyes did not follow the surveyor to the other side")
	target.queue_free()
	for frame in 24:
		await physics_frame
	if not is_zero_approx(actor._glance_yaw) or not is_zero_approx(actor._eye_yaw) or actor._notice_expression != 0.0:
		return _fail("A lost target left the eyes, head, or brow locked")
	fixture.queue_free()
	print("GSA_OTA_PEDESTRIAN_GLANCE_PASS")
	print("GSA_OTA_EYES_LEAD_GLANCE_PASS")
	print("GSA_OTA_BRIEF_BROW_NOTICE_PASS")
	print("GSA_OTA_RESIDENT_GLANCE_SHOULDERS_PASS")
	if _capture_dir.is_empty():
		return true
	if not await _capture_glance_poses(resident, glance_yaw):
		return false
	return await _capture_eye_gaze(resident)


func _capture_glance_poses(resident: Pedestrian, yaw: float) -> bool:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(960, 540)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.80
	view.add_child(camera)
	camera.position = Vector3(0, 1.52, -4)
	camera.look_at(Vector3(0, 1.50, 0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-28, 145, 0)
	light.light_energy = 1.30
	view.add_child(light)
	for i in 3:
		var model := StreetHuman.new()
		model.variant = 2
		model.skin = resident.skin
		model.jacket = resident.jacket
		model.position.x = (1.0 - i) * 0.42
		model.rotation.y = -0.20
		view.add_child(model)
		model.stride(0.85, 0.75, 0.32)
		model.look_sideways([0.0, yaw, -yaw][i])
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-pedestrian-glance.png")) != OK:
		return _fail("Could not render the pedestrian glance poses")
	return true


func _capture_eye_gaze(resident: Pedestrian) -> bool:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(960, 320)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.30
	view.add_child(camera)
	camera.position = Vector3(0, 1.625, -4.0)
	camera.look_at(Vector3(0, 1.625, 0.0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-15, 163, 0)
	light.light_energy = 1.35
	view.add_child(light)
	var models: Array[StreetHuman] = []
	for i in 3:
		var model := StreetHuman.new()
		model.variant = 2
		model.skin = resident.skin
		model.position.x = (1.0 - i) * 0.25
		view.add_child(model)
		models.append(model)
		model.set_process(false)
		model.look_sideways(0.0, (float(i) - 1.0) * StreetHuman.EYE_YAW_LIMIT)
	for frame in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-eye-gaze.png")) != OK:
		view.queue_free()
		return _fail("Could not render eye gaze with the head held still")
	for i in models.size():
		models[i].look_sideways(0.0, (float(i) - 1.0) * StreetHuman.EYE_YAW_LIMIT, 0.0 if i == 1 else 1.0)
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	image = view.get_texture().get_image()
	view.queue_free()
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join("street-brow-notice.png")) != OK:
		return _fail("Could not render the brow reaction with the head held still")
	print("GSA_OTA_RENDERED_EYE_GAZE_PASS")
	print("GSA_OTA_RENDERED_BROW_NOTICE_PASS")
	return true


func _verify_grounded_rest(walker: Walker) -> bool:
	for frame in 8:
		await physics_frame
	var avatar := walker._avatar
	var anchor := walker.global_position
	var camera_anchor := walker._camera.global_position
	var ankle_anchors := [avatar._ankles[0].global_position, avatar._ankles[1].global_position]
	var min_shoulder := INF
	var max_shoulder := -INF
	var min_breath := INF
	var max_breath := -INF
	walker._rest_clock = 2.5
	for frame in 95:
		await physics_frame
		var shoulder := avatar._body.to_global(Vector3(0.0, 1.36, 0.0))
		min_shoulder = minf(min_shoulder, shoulder.x)
		max_shoulder = maxf(max_shoulder, shoulder.x)
		min_breath = minf(min_breath, shoulder.y)
		max_breath = maxf(max_breath, shoulder.y)
		for side in 2:
			if avatar._ankles[side].global_position.distance_to(ankle_anchors[side]) > 0.001:
				return _fail("A surveyor's shoe slid during a stationary weight shift")
		if walker.global_position.distance_to(anchor) > 0.001:
			return _fail("Idle pose moved the surveyor's collision body")
		if walker._camera.global_position.distance_to(camera_anchor) > 0.001:
			return _fail("Idle pose moved the on-foot camera")
	var sway := max_shoulder - min_shoulder
	var breath := max_breath - min_breath
	if sway < 0.023 or sway > 0.075 or breath < 0.003 or breath > 0.013:
		return _fail("Surveyor idle appeared frozen or exaggerated: %.4f m sway, %.4f m breath" % [sway, breath])
	print("GSA_OTA_GROUNDED_WEIGHT_SHIFT_PASS")
	print("Standing torso moved %.3f m across and %.3f m vertically; both shoes stayed planted" % [sway, breath])
	return true


func _verify_surveyor_jog(player: Walker) -> bool:
	# A disposable walker uses the actual keyboard/collision loop on open asphalt.
	# Keep the real mission's spawn and survey car untouched.
	player.set_physics_process(false)
	var fixture := Node3D.new()
	current_scene.add_child(fixture)
	var camera := Camera3D.new()
	camera.name = "Camera"
	fixture.add_child(camera)
	var runner := Walker.new()
	runner.position = Vector3(-17.0, 0.9, 12.0)
	fixture.add_child(runner)
	for frame in 8:
		await physics_frame
	var start := runner.global_position
	var previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var in_support_before := [false, false]
	var support_pairs := 0
	var air := 0
	var contacts := 0
	var last_contact := 0
	var slide := 0.0
	var stance_gap := 0.0
	var swing_peak := 0.0
	_key(KEY_W, true)
	for frame in 101:
		await physics_frame
		var contact := runner._contact_index(runner._stride)
		if contact != last_contact:
			contacts += 1
			last_contact = contact
		if frame < 14:
			continue
		var in_flight := true
		var ground := runner.global_position.y + runner._avatar.position.y
		for side in 2:
			var ankle := runner._avatar._ankles[side]
			var sole := ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
			var phase := fposmod(runner._stride / StreetHuman.JOG_CYCLE_METRES + side * 0.5, 1.0)
			var supported := phase < StreetHuman.JOG_STANCE - 0.0001
			var toe := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183))
			var heel := ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069))
			var gap := minf(toe.y, heel.y) - ground
			in_flight = in_flight and gap > 0.020
			if supported:
				stance_gap = maxf(stance_gap, maxf(absf(toe.y - ground), absf(heel.y - ground)))
				if in_support_before[side]:
					slide = maxf(slide, sole.distance_to(previous[side]))
					support_pairs += 1
			else:
				swing_peak = maxf(swing_peak, gap)
			previous[side] = sole
			in_support_before[side] = supported
		air += int(in_flight)
	var distance := start.distance_to(runner.global_position)
	var turn_ok := await _check_live_jog_turn(runner)
	_key(KEY_W, false)
	var arms_ok := _verify_jog_elbow_follow(runner._avatar)
	fixture.queue_free()
	player.set_physics_process(true)
	if not turn_ok or not arms_ok:
		return false
	if distance < 7.3 or distance > 7.7 or contacts != 6 or support_pairs < 40 or air < 18 or \
			slide > 0.001 or stance_gap > 0.001 or swing_peak < 0.18:
		return _fail("Jog measured %.3fm, %d contacts, %d support, %d air, %.5fm drift, %.5fm gap, %.3fm swing" %
			[distance, contacts, support_pairs, air, slide, stance_gap, swing_peak])
	print("GSA_OTA_SURVEYOR_JOG_PASS")
	print("Keyboard jog travelled %.2f m with %d contacts, %.5f m support drift and %.3f m swing clearance." %
		[distance, contacts, slide, swing_peak])
	return true


func _verify_jog_elbow_follow(model: StreetHuman) -> bool:
	for side in 2:
		var expected_peak := 1.5 * PI - PI * side
		var high := -INF
		var high_phase := 0.0
		var first := INF
		var last := -INF
		for i in range(-120, 150):
			var phase := expected_peak + float(i) * 0.012
			var cycle := phase / TAU - 0.5 + StreetHuman.JOG_STANCE * 0.5
			model.jog(cycle * StreetHuman.JOG_CYCLE_METRES * model.scale.x, 1.0)
			var shoulder := model._shoulders[side].rotation.x
			var elbow := model._arm_rigs[side].get_bone_pose_rotation(1).get_angle()
			if shoulder > high:
				high = shoulder
				high_phase = phase
			if elbow > 0.58:
				first = minf(first, phase)
				last = maxf(last, phase)
		var lag := (first + last) * 0.5 - high_phase
		if last <= first or absf(lag - 0.39) > 0.022:
			return _fail("The surveyor jog needs both forearms to follow the shoulder, not hinge in step.")
		print("Surveyor jog arm %d: %.3f rad lag behind shoulder." % [side, lag])
	print("GSA_OTA_SURVEYOR_JOG_ELBOW_FOLLOW_PASS")
	return true


func _check_live_jog_turn(runner: Walker) -> bool:
	var side := -1
	for frame in 20:
		var phase := fposmod(runner._stride / StreetHuman.JOG_CYCLE_METRES, 0.5)
		var support := runner._contact_index(runner._stride) % 2
		if phase >= 0.035 and phase <= 0.095 and runner._shoe_held[support]:
			side = support
			break
		await physics_frame
	if side < 0:
		return _fail("Could not find a live planted foot before the turn")
	var shoe := runner._avatar._ankles[side]
	var planted := shoe.global_transform
	var start := runner.global_position
	_key(KEY_W, false)
	_key(KEY_A, true)
	var held_frames := 0
	var hold_error := 0.0
	var yaw_error := 0.0
	var release_seen := false
	var fastest_input := 0.0
	for frame in 11:
		await physics_frame
		if frame == 0:
			fastest_input = start.x - runner.global_position.x
		var distance := shoe.global_position.distance_to(planted.origin)
		if not release_seen and distance <= 0.002:
			held_frames += 1
			hold_error = maxf(hold_error, distance)
			yaw_error = maxf(yaw_error, shoe.global_basis.get_rotation_quaternion().angle_to(
				planted.basis.get_rotation_quaternion()))
		else:
			release_seen = true
	_key(KEY_A, false)
	var west := start.x - runner.global_position.x
	if fastest_input < 0.070 or west < 0.79 or absf(start.z - runner.global_position.z) > 0.002 or \
			held_frames < 3 or not release_seen or yaw_error > 0.002:
		return _fail("Jog turn: first response %.4f m, travel %.4f m, %d frames of support, %.5f rad yaw" %
			[fastest_input, west, held_frames, yaw_error])
	print("GSA_OTA_PLANTED_JOG_TURN_PASS")
	print("Keyboard 90-degree cut moved %.3f m immediately and held the shoe for %d frames within %.5f m." %
		[fastest_input, held_frames, hold_error])
	return true


func _cannot_enter_through_wall(walker: CharacterBody3D, car: SurveyCar) -> bool:
	# The normal opening positions are within reach. Put a solid wall between
	# them and exercise the actual key and UI, then restore the normal scene.
	var obstacle := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.18, 3.0, 3.0)
	collider.shape = box
	obstacle.add_child(collider)
	current_scene.add_child(obstacle)
	obstacle.global_position = walker.global_position.lerp(car.global_position, 0.5)
	for frame in range(3):
		await physics_frame
	await _tap(KEY_E)
	var blocked: bool = not car.occupied and walker.visible and current_scene.get_node("HUD/Driving").text.is_empty()
	obstacle.queue_free()
	await physics_frame
	if not blocked:
		return _fail("An intervening wall did not block vehicle entry and its prompt")
	print("GSA_OTA_CAR_ENTRY_BLOCKS_WALL")
	return true


func _drive(walker: CharacterBody3D, car: SurveyCar) -> bool:
	var engine: AudioStreamPlayer = current_scene.get_node("VehicleAudio/Engine")
	var scrub: AudioStreamPlayer = current_scene.get_node("VehicleAudio/CornerScrub")
	if car._driver == null or car._driver.visible or current_scene.get_node("TrafficEast")._driver != null:
		return _fail("The parked survey car or ambient traffic showed a duplicate surveyor")
	await _tap(KEY_E)
	if not await BoardingWait.until_seated(self, car):
		return _fail("Could not enter the survey car")
	await process_frame
	if DisplayServer.get_name() != "headless" and not engine.playing:
		return _fail("Engine sound did not start on car entry")
	var idle_pitch := engine.pitch_scale
	if not car.occupied or walker.visible:
		return _fail("Could not enter the survey car")
	if not _verify_seated_driver(car) or not _verify_wheel_grip(car) or not await _capture_seated_driver(car):
		return false
	_key(KEY_A, true)
	for frame in 16:
		await physics_frame
	if not is_zero_approx(car._driver._body.rotation.z):
		return _fail("Turning the wheel while parked threw the surveyor sideways")
	var left_contact := car._wheel_roll > 0.90 and _verify_wheel_grip(car)
	if left_contact:
		left_contact = await _capture_seated_driver(car, true)
	_key(KEY_A, false)
	for frame in 16:
		await physics_frame
	if not left_contact:
		return _fail("The left turn did not keep both driver palms on the wheel")
	if not SurveyLamps.pair_matches(car, "Brake", 0.0) or not SurveyLamps.pair_matches(car, "Reverse", 0.0):
		return _fail("Both rear lamp pairs must start unlit on the existing fleet program")
	var start := car.position
	_key(KEY_W, true)
	for frame in range(90):
		await physics_frame
	if car.position.z > start.z - 4.0 or car.speed < 5.0:
		return _fail("Car failed to accelerate on the road")
	if not SurveyLamps.pair_matches(car, "Reverse", 0.0):
		return _fail("Driving forward lit the reverse lenses")
	await _tap(KEY_E)
	if not car.occupied:
		return _fail("Player could exit the car while moving")
	if engine.pitch_scale <= idle_pitch:
		return _fail("Engine pitch did not respond to acceleration")
	if scrub.volume_db > -55.0:
		return _fail("Corner scrub is audible while accelerating straight")
	var yaw := car.rotation.y
	_key(KEY_D, true)
	for frame in range(22):
		await physics_frame
	if scrub.volume_db > -40.0 and car.steering_yaw_rate > 0.0:
		print("GSA_OTA_CORNER_SCRUB_PASS")
	else:
		return _fail("Corner scrub did not respond to a moving turn")
	if car._wheel_roll > -0.80 or absf(car._driver._head_pivot.rotation.y) < 0.09 or not _verify_wheel_grip(car):
		return _fail("The right turn did not keep both driver palms on the wheel")
	print("GSA_OTA_DRIVER_WHEEL_GRIP_PASS")
	var lean := car._driver._body.rotation.z
	if lean < 0.030 or lean > SurveyCar.CABIN_ROLL_LIMIT + 0.0001:
		return _fail("The moving right turn did not produce a bounded outward weight shift")
	if not _verify_seated_driver(car):
		return false
	var seat := Vector3.UP * StreetHuman.HIP_HEIGHT
	var neutral_seat := Basis(Vector3.RIGHT, -0.065) * seat
	if (car._driver._body.transform * seat).distance_to(neutral_seat) > 0.0001:
		return _fail("The surveyor slid away from the seat during the weight shift")
	if not await _capture_seated_driver(car, true, "street-corner-weight-shift.png"):
		return false
	_key(KEY_D, false)
	_key(KEY_W, false)
	if is_equal_approx(car.rotation.y, yaw):
		return _fail("Steering failed to turn the car")
	if get_root().get_camera_3d().global_position.distance_to(car.global_position) > 9.0:
		return _fail("Chase camera lost the car")
	for frame in range(3):
		await physics_frame
	if not SurveyLamps.pair_matches(car, "Brake", 0.0):
		return _fail("Coasting illuminated the brake lenses")
	_key(KEY_SPACE, true)
	for frame in range(5):
		await physics_frame
	if not SurveyLamps.pair_matches(car, "Brake", 1.35) or car.speed <= 0.0:
		return _fail("Brake lenses did not light while slowing")
	for frame in range(75):
		await physics_frame
	if scrub.volume_db > -55.0:
		return _fail("Corner scrub is audible at a stop")
	if not is_zero_approx(car.speed) or not SurveyLamps.pair_matches(car, "Brake", 1.35):
		return _fail("The car must stop with the brake lenses still lit")
	if not is_zero_approx(car._driver._body.rotation.z) or not _verify_wheel_grip(car):
		return _fail("The driver failed to settle back into the seat after the corner")
	print("GSA_OTA_SEATED_WEIGHT_SHIFT_PASS")
	if not await _capture("brake-held"):
		return false
	_key(KEY_SPACE, false)
	for frame in range(3):
		await physics_frame
	if not SurveyLamps.pair_matches(car, "Brake", 0.0) or not is_zero_approx(car.speed):
		return _fail("Releasing the brake did not turn the lenses off at rest")
	print("GSA_OTA_BRAKE_LENSES_PASS")
	if not await _capture("chase-camera"):
		return false
	var camera := get_root().get_camera_3d()
	_key(KEY_R, true)
	for frame in range(3):
		await physics_frame
	if (camera.global_position - car.global_position).dot(car.global_basis.z) >= -0.5:
		return _fail("Holding R did not reveal the road behind the car")
	if not await _capture("rear-view"):
		return false
	_key(KEY_R, false)
	for frame in range(3):
		await physics_frame
	if (camera.global_position - car.global_position).dot(car.global_basis.z) <= 0.5:
		return _fail("Releasing R did not restore the chase camera")
	_key(KEY_S, true)
	_key(KEY_SPACE, true)
	for frame in range(5):
		await physics_frame
	if not SurveyLamps.pair_matches(car, "Reverse", 0.0) or not is_zero_approx(car.speed):
		return _fail("Reverse lenses lit without reversing")
	_key(KEY_SPACE, false)
	for frame in range(12):
		await physics_frame
	if not SurveyLamps.pair_matches(car, "Reverse", 1.12) or not SurveyLamps.pair_matches(car, "Brake", 0.0) or car.speed >= -0.25:
		return _fail("Reverse lenses did not distinguish backing up from braking")
	if not await _capture("reversing"):
		return false
	_key(KEY_S, false)
	_key(KEY_SPACE, true)
	for frame in range(30):
		await physics_frame
	if not is_zero_approx(car.speed) or not SurveyLamps.pair_matches(car, "Reverse", 0.0) or not SurveyLamps.pair_matches(car, "Brake", 1.35):
		return _fail("The reverse lenses did not turn off at a braked stop")
	_key(KEY_SPACE, false)
	print("GSA_OTA_REVERSE_LENSES_PASS")
	await _tap(KEY_E)
	for frame in 120:
		if walker.is_physics_processing():
			break
		await physics_frame
	await process_frame
	if car.occupied or not walker.visible or car._driver.visible or not walker.is_physics_processing():
		return _fail("The driver representation stayed visible after leaving the car")
	print("GSA_OTA_SEATED_SURVEYOR_PASS")
	if not SurveyLamps.pair_matches(car, "Brake", 0.0):
		return _fail("The brake lenses stayed lit after leaving the car")
	if not SurveyLamps.pair_matches(car, "Reverse", 0.0):
		return _fail("The reverse lenses stayed lit after leaving the car")
	if engine.playing or scrub.playing:
		return _fail("Vehicle sound stayed active after car exit")
	return true


func _verify_seated_driver(car: SurveyCar) -> bool:
	if not car._driver.visible or not car._driver.surveyor:
		return _fail("The occupied cabin did not show the seated surveyor")
	for i in 4:
		var pane: MeshInstance3D = car.get_node_or_null("CabinPane%d" % i)
		var glass := pane.material_override as StandardMaterial3D if pane != null else null
		if glass == null or glass.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or \
				glass.albedo_color.a >= 0.75:
			return _fail("An opaque panel hid the seated driver")
	var hat := car._driver._head_pivot.get_node("Headwear")
	var roof_clearance := INF
	for part: MeshInstance3D in hat.find_children("*", "MeshInstance3D", true, false):
		for vertex in part.mesh.get_faces():
			var point := car.to_local(part.to_global(vertex))
			roof_clearance = minf(roof_clearance, 0.6985 - point.y)
	var driver_head := car.to_local(car._driver._head_pivot.global_position)
	if roof_clearance < 0.003 or driver_head.y < 0.43 or driver_head.x > -0.20:
		return _fail("The surveyor did not fit the driver’s side below the roof: %.4f m" % roof_clearance)
	return true


func _verify_wheel_grip(car: SurveyCar) -> bool:
	var column: MeshInstance3D = car.get_node_or_null("SteeringColumn")
	var shaft := column.mesh as CylinderMesh if column != null else null
	if shaft == null or column.to_global(Vector3.UP * shaft.height * 0.5).distance_to(
			car._wheel.global_position) > 0.001:
		return _fail("The steering column did not reach the wheel hub")
	for side in 2:
		var anchor := SurveyCar.WHEEL_LEFT if side == 0 else SurveyCar.WHEEL_RIGHT
		var target := car._wheel.to_global(anchor)
		var palm := car._driver.wheel_palm_position(side)
		var gap := palm.distance_to(target)
		if gap > 0.004:
			return _fail("Driver palm separated from the wheel by %.5f m" % gap)
	return true


func _capture_seated_driver(car: SurveyCar, grip_detail := false, name := "") -> bool:
	if _capture_dir.is_empty():
		return true
	# Use the real occupied world and a second camera. The player's chase
	# camera never changes position or focus for the diagnostic.
	var view := SubViewport.new()
	view.world_3d = current_scene.get_viewport().world_3d
	view.size = Vector2i(960, 540)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	var camera_point := Vector3(0.24, 0.618, -0.52) if grip_detail else Vector3(-1.65, 0.91, -2.22)
	var look := Vector3(-0.31, 0.394, -0.15) if grip_detail else Vector3(-0.24, 0.47, -0.20)
	camera.global_position = car.to_global(camera_point)
	camera.look_at(car.to_global(look))
	camera.fov = 55.0 if grip_detail else 50.0
	camera.make_current()
	for i in 6:
		await process_frame
		camera.global_position = car.to_global(camera_point)
		camera.look_at(car.to_global(look))
	await _draw_street_image()
	var image := view.get_texture().get_image()
	view.queue_free()
	if name.is_empty():
		name = "street-steering-grip.png" if grip_detail else "street-seated-surveyor.png"
	if image == null or image.is_empty() or image.save_png(_capture_dir.path_join(name)) != OK:
		return _fail("Could not render the surveyor at the wheel")
	return true


func _tap(code: Key) -> void:
	_key(code, true)
	for frame in range(3):
		await physics_frame
	_key(code, false)
	await physics_frame


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _fail(reason: String) -> bool:
	push_error(reason)
	return false


func _draw_street_image() -> void:
	if _sample_drive_draws:
		RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	if _sample_drive_draws:
		RenderingServer.render_loop_enabled = false


func _capture(name: String) -> bool:
	if _capture_dir.is_empty():
		return true
	if DisplayServer.get_name() == "headless":
		return _fail("Street capture requires a graphical display")
	# Give procedural textures and camera smoothing time to settle.
	for frame in range(20):
		await process_frame
	await _draw_street_image()
	var frame_image := get_root().get_texture().get_image()
	if frame_image == null or frame_image.is_empty():
		return _fail("Godot did not render a street frame")
	var expanded: String = _capture_dir.path_join(name + ".png")
	if frame_image.save_png(expanded) != OK:
		return _fail("Could not write " + expanded)
	print("GSA_OTA_STREET_CAPTURED ", name)
	return true

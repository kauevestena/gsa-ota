extends "res://tests/street_cast_review.gd"
## Compare the game's actual skin paint to the identical unpigmented geometry.
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

const VIEW := Vector2i(960, 540)
var _raster_diagnostics := 0
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D, 600], [KEY_W, 90], [0, 1300]]

func _run() -> void:
	if not _scope():
		return _fail("Commuter lower face scope did not preserve all six cast profiles")
	print("GSA_OTA_COMMUTER_LOWER_FACE_SCOPE_PASS 18")
	if _scope_only:
		quit()
		return
	var accepted := await _observe_lower_face()
	RenderingServer.render_loop_enabled = true
	if accepted:
		accepted = await _finish_mix()
	var retiring := current_scene.get_instance_id()
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Expected ordinary Title exit")
	for i in 4:
		await process_frame
	if is_instance_id_valid(retiring):
		return _fail("Street scene did not retire")
	print("GSA_OTA_COMMUTER_LOWER_FACE_NORMAL_EXIT_PASS")
	if not _census:
		await RenderingServer.frame_post_draw
		await process_frame
	if not accepted:
		return _fail("Lower-face route or cleanup failed")
	print("GSA_OTA_COMMUTER_LOWER_FACE_FRAMING_PASS 2" if _census else "GSA_OTA_COMMUTER_LOWER_FACE_NATIVE_PASS 2")
	quit.call_deferred(0)


func _finish_mix() -> bool:
	var walker := current_scene.get_node("Walker")
	var audio := walker._footsteps as AudioStreamPlayer3D
	if audio == null and not _census:
		return false
	var deadline := Time.get_ticks_msec() + 800
	while audio != null and audio.playing and Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame
	if audio != null and audio.playing:
		return false
	var until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
	while Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame
	return true


func _observe_lower_face() -> bool:
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		printerr("Expected normal Street focus")
		return false
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(1) as Node3D
	var model := resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	var shell := model.find_child("FaceSkin", true, false) as MeshInstance3D
	if shell == null or model.face_id != 2 or model.outfit_id != "crossbody commuter":
		printerr("Ordinary commuter resident is missing")
		return false
	var live := shell.mesh as ArrayMesh
	var shape: Vector4 = Human.HEADS[2]
	var stock_mesh := Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, 2, model.skin, true, true, true, true, true, true, true, true, true, true, true, true, false))
	var expected := Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, 2, model.skin))
	var reference := stock_mesh.surface_get_arrays(0)
	var newer := live.surface_get_arrays(0)
	if expected.surface_get_arrays(0) != newer:
		printerr("The ordinary walking resident is not using the prepared skin")
		return false
	if reference[Mesh.ARRAY_VERTEX] != newer[Mesh.ARRAY_VERTEX] or reference[Mesh.ARRAY_INDEX] != newer[Mesh.ARRAY_INDEX]:
		printerr("Face geometry unexpectedly diverged")
		return false
	var vertices: PackedVector3Array = reference[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = reference[Mesh.ARRAY_INDEX]
	var touched := {}
	var focus := {}
	for i in range(0, indices.size(), 3):
		var move := false
		for j in 3:
			var k := indices[i + j]
			var a: Color = reference[Mesh.ARRAY_COLOR][k]
			var b: Color = newer[Mesh.ARRAY_COLOR][k]
			if a != b:
				move = true
				if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b))) > 0.025:
					focus[k] = vertices[k]
		if move:
			for j in 3:
				touched[indices[i + j]] = vertices[indices[i + j]]
	if focus.is_empty() or touched.size() <= focus.size():
		printerr("Painted face region missing")
		return false
	var found := {}
	var accepted := {}
	RenderingServer.render_loop_enabled = false
	var tick := 0
	for leg: Array in ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for _i in range(leg[1]):
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0, 0.04, 0))
			var head: Vector3 = model.to_global(Vector3(0, 1.72, 0))
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			var incidence := (-shell.global_basis.z.normalized()).dot(shell.global_position.direction_to(camera.global_position))
			if depth < 2.0 or depth > 7.2 or incidence < 0.40 or not walker.is_on_floor() or not _readable(walker, camera, feet, head, depth):
				continue
			if incidence < 0.80 and incidence >= 0.75:
				continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			var rect := _jaw_rect(camera, shell, focus.values())
			var outer := _jaw_rect(camera, shell, touched.values())
			if not root.get_visible_rect().grow(-8).encloses(outer):
				continue
			var size := rect.get_area()
			if not found.has(mode) or size > found[mode][0]:
				if not _census and not accepted.has(mode) and outer.size.y > 6.0 and rect.size.x > 8.0:
					if _draw_compare(shell, live, stock_mesh, shell.material_override, shell.material_override,
							Rect2i(outer.grow(3)), mode, tick):
						accepted[mode] = true
				found[mode] = [size, tick, depth, incidence, str(rect), str(outer)]
			if not _census and accepted.size() == 2:
				break
		if key != 0:
			_key(key, false)
		if not _census and accepted.size() == 2:
			break
	shell.mesh = live
	RenderingServer.render_loop_enabled = true
	print("GSA_OTA_COMMUTER_LOWER_FACE_FRAMING ", JSON.stringify(found))
	if (_census and found.size() != 2) or (not _census and accepted.size() != 2):
		printerr("Need two normal walking camera views: " + str(found))
		return false
	return true

func _jaw_rect(camera: Camera3D, shell: MeshInstance3D, points: Array) -> Rect2:
	var rect := Rect2(camera.unproject_position(shell.to_global(points[0])), Vector2.ZERO)
	for p: Vector3 in points:
		rect = rect.expand(camera.unproject_position(shell.to_global(p)))
	return rect


func _draw_compare(cap: MeshInstance3D, live: ArrayMesh, stock: ArrayMesh, candidate: Material, original: Material,
		crop: Rect2i, label: String, tick: int) -> bool:
	cap.mesh = stock
	cap.material_override = original
	var a := _pixels()
	cap.mesh = live
	cap.material_override = candidate
	var b := _pixels()
	cap.mesh = stock
	cap.material_override = original
	var aa := _pixels()
	cap.mesh = live
	cap.material_override = candidate
	if a.is_empty() or a.size() != b.size() or a != aa:
		if _raster_diagnostics < 12:
			_raster_diagnostics += 1
			print("GSA_OTA_COMMUTER_LOWER_FACE_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
		return false
	var count := 0
	var outside := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta > 0 and not crop.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			outside += 1
		if delta >= 4:
			count += 1
	if _raster_diagnostics < 12:
		_raster_diagnostics += 1
		print("GSA_OTA_COMMUTER_LOWER_FACE_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Lower-face pigment changed unrelated pixels: ", outside)
		return false
	if count < 14:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("commuter-lower-face-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve commuter-lower-face evidence ", path)
				return false
	print("GSA_OTA_COMMUTER_LOWER_FACE_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


func _scope() -> bool:
	for id in Human.HEADS.size():
		var shape: Vector4 = Human.HEADS[id]
		var stock: Array = Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id], true, true, true, true, true, true, true, true, true, true, true, true, false)
		var current: Array = Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id])
		for field in Mesh.ARRAY_MAX:
			if (id != 2 or field != Mesh.ARRAY_COLOR) and stock[field] != current[field]:
				return false
		if id != 2:
			continue
		var changed := 0
		var maximum := 0.0
		for i in stock[Mesh.ARRAY_COLOR].size():
			var a: Color = stock[Mesh.ARRAY_COLOR][i]
			var b: Color = current[Mesh.ARRAY_COLOR][i]
			if a == b:
				continue
			var at: Vector3 = stock[Mesh.ARRAY_VERTEX][i]
			if at.y <= 0.0 or at.y >= 0.041 or at.z >= -0.039 or a.a != b.a:
				return false
			changed += 1
			maximum = maxf(maximum, absf(a.r - b.r) * 255.0)
		print("COMMUTER_LOWER_SCOPE_COUNT ", changed, " max ", maximum)
		if changed != 18 or maximum < 13.0:
			return false
	return true

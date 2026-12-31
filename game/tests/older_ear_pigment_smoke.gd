extends "res://tests/street_cast_review.gd"
## Compare actual older-resident ear paint with identical geometry.
const Ear = preload("res://street/street_ear.gd")
const Human = preload("res://street/street_human.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

const VIEW := Vector2i(960, 540)
var _raster_diagnostics := 0
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D, 50], [KEY_W, 220], [0, 2300]]

func _run() -> void:
	if not _scope():
		return _fail("Older ear pigment scope did not preserve all six cast profiles")
	print("GSA_OTA_OLDER_EAR_PIGMENT_SCOPE_PASS 42")
	if _scope_only:
		quit()
		return
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected normal Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(0) as Node3D
	var model := resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	var shell := model.find_child("EarShellPair", true, false) as MeshInstance3D
	if shell == null or model.face_id != 1 or model.outfit_id != "work jacket":
		return _fail("Ordinary older work-jacket resident is missing")
	var live := shell.mesh as ArrayMesh
	var stock_mesh := ArrayMesh.new()
	stock_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Ear._paired_arrays(1,model.skin,true,false))
	var expected := ArrayMesh.new()
	expected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Ear._paired_arrays(1,model.skin))
	var reference := stock_mesh.surface_get_arrays(0)
	var newer := live.surface_get_arrays(0)
	if expected.surface_get_arrays(0) != newer:
		return _fail("The ordinary walking resident is not using the prepared skin")
	if reference[Mesh.ARRAY_VERTEX] != newer[Mesh.ARRAY_VERTEX] or reference[Mesh.ARRAY_INDEX] != newer[Mesh.ARRAY_INDEX]:
		return _fail("Face geometry unexpectedly diverged")
	var vertices: PackedVector3Array = reference[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = reference[Mesh.ARRAY_INDEX]
	var touched := {}
	var focus := {-1: [], 1: []}
	for i in range(0, indices.size(), 3):
		var move := false
		for j in 3:
			var k := indices[i + j]
			var a: Color = reference[Mesh.ARRAY_COLOR][k]
			var b: Color = newer[Mesh.ARRAY_COLOR][k]
			if a != b:
				move = true
				focus[-1 if vertices[k].x<0 else 1].append(vertices[k])
		if move:
			for j in 3:
				touched[indices[i + j]] = vertices[indices[i + j]]
	if focus[-1].is_empty() or focus[1].is_empty() or touched.is_empty():
		return _fail("Painted face region missing")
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
			if depth < 2.0 or depth > 7.1 or not walker.is_on_floor() or not _readable(walker, camera, feet, head, depth):
				continue
			var bounds: Array[Rect2i] = []
			for side: int in [-1, 1]:
				var points: Array = []
				for at: Vector3 in touched.values():
					if (at.x < 0.0) == (side < 0):
						points.append(at)
				bounds.append(Rect2i(_jaw_rect(camera, shell, points).grow(3)))
			for side: int in [-1, 1]:
				var incidence := (shell.global_basis.x * side).normalized().dot(shell.global_position.direction_to(camera.global_position))
				if incidence < 0.12:
					continue
				var mode := "oblique" if incidence < 0.45 else "side"
				var rect := _jaw_rect(camera, shell, focus[side])
				if rect.size.x < 1.0 or rect.size.y < 3.0 or not root.get_visible_rect().grow(-15).encloses(rect):
					continue
				var size := rect.get_area()
				if not found.has(mode) or size > found[mode][0]:
					if not _census and not accepted.has(mode):
						if _draw_compare(shell, live, stock_mesh, shell.material_override, shell.material_override, bounds, mode, tick):
							accepted[mode] = true
					found[mode] = [size, tick, depth, incidence, str(rect)]
			if not _census and accepted.size() == 2:
				break
		if key != 0:
			_key(key, false)
		if not _census and accepted.size() == 2:
			break
	shell.mesh = live
	RenderingServer.render_loop_enabled = true
	print("GSA_OTA_OLDER_EAR_PIGMENT_FRAMING ", JSON.stringify(found))
	if (_census and found.size() != 2) or (not _census and accepted.size() != 2):
		return _fail("Need two normal walking camera views: " + str(found))
	var street := current_scene.get_instance_id()
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Normal Title return missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var stop := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < stop:
			await process_frame
	for i in 4:
		await process_frame
	if is_instance_id_valid(street):
		return _fail("Street scene did not retire")
	print("GSA_OTA_OLDER_EAR_PIGMENT_NORMAL_EXIT_PASS")
	print("GSA_OTA_OLDER_EAR_PIGMENT_FRAMING_PASS 2" if _census else "GSA_OTA_OLDER_EAR_PIGMENT_NATIVE_PASS 2")
	quit()

func _jaw_rect(camera: Camera3D, shell: MeshInstance3D, points: Array) -> Rect2:
	var rect := Rect2(camera.unproject_position(shell.to_global(points[0])), Vector2.ZERO)
	for p: Vector3 in points:
		rect = rect.expand(camera.unproject_position(shell.to_global(p)))
	return rect


func _draw_compare(cap: MeshInstance3D, live: ArrayMesh, stock: ArrayMesh, candidate: Material, original: Material,
		crop: Array[Rect2i], label: String, tick: int) -> bool:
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
			print("GSA_OTA_OLDER_EAR_PIGMENT_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
		return false
	var count := 0
	var outside := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta > 0 and not (crop[0].has_point(Vector2i(i % VIEW.x, i / VIEW.x)) or crop[1].has_point(Vector2i(i % VIEW.x, i / VIEW.x))):
			outside += 1
		if delta >= 4:
			count += 1
	if _raster_diagnostics < 12:
		_raster_diagnostics += 1
		print("GSA_OTA_OLDER_EAR_PIGMENT_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Ear pigment changed unrelated pixels: ", outside)
		return false
	if count < 4:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("older-ear-pigment-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve older-ear-pigment evidence ", path)
				return false
	print("GSA_OTA_OLDER_EAR_PIGMENT_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


func _scope() -> bool:
	for id in Human.HEADS.size():
		var stock: Array = Ear._paired_arrays(id, COMPLEXIONS[id], true, false)
		var current: Array = Ear._paired_arrays(id, COMPLEXIONS[id])
		for field in Mesh.ARRAY_MAX:
			if (id != 1 or field != Mesh.ARRAY_COLOR) and stock[field] != current[field]:
				return false
		if id != 1:
			continue
		var changed := 0
		var maximum := 0.0
		for i in stock[Mesh.ARRAY_COLOR].size():
			var a: Color = stock[Mesh.ARRAY_COLOR][i]
			var b: Color = current[Mesh.ARRAY_COLOR][i]
			if a == b:
				continue
			var at: Vector3 = stock[Mesh.ARRAY_VERTEX][i]
			if absf(at.x) <= 0.073 or absf(at.x) >= 0.093 or a.a != b.a:
				return false
			changed += 1
			maximum = maxf(maximum, maxf(absf(a.r - b.r), maxf(absf(a.g-b.g), absf(a.b-b.b))) * 255.0)
		print("OLDER_EAR_COLOR ", changed, " ", maximum)
		if changed != 42 or maximum < 20.0:
			return false
	return true

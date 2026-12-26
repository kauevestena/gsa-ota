extends "res://tests/street_cast_review.gd"
## Compare the older resident's rounded nasal tip on the original face shell.
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const Probe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

const VIEW := Vector2i(960, 540)
var _raster_diagnostics := 0
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D, 50], [KEY_W, 220], [0, 2300]]

func _run() -> void:
	if not _scope() or not _dependent_poses():
		return _fail("Older bridge scope did not preserve all six cast profiles")
	print("GSA_OTA_OLDER_BRIDGE_SCOPE_PASS 4 10")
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
	var shell := model.find_child("FaceSkin", true, false) as MeshInstance3D
	if shell == null or model.face_id != 1:
		return _fail("Ordinary older resident is missing")
	var live := shell.mesh as ArrayMesh
	var shape: Vector4 = Human.HEADS[1]
	var stock_mesh := Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, 1, model.skin, true, true, true, true, true, true, false))
	var expected := Face._mesh_from_samples(Face._painted_shell(shape.z, shape.w, 1, model.skin))
	var reference := stock_mesh.surface_get_arrays(0)
	var newer := live.surface_get_arrays(0)
	if expected.surface_get_arrays(0) != newer:
		return _fail("The ordinary walking resident is not using the prepared skin")
	if reference[Mesh.ARRAY_INDEX] != newer[Mesh.ARRAY_INDEX]:
		return _fail("Facial topology unexpectedly diverged")
	var vertices: PackedVector3Array = reference[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = reference[Mesh.ARRAY_INDEX]
	var touched := {}
	var focus := {}
	for i in range(0, indices.size(), 3):
		var move := false
		for j in 3:
			var k := indices[i+j]
			if reference[Mesh.ARRAY_VERTEX][k] != newer[Mesh.ARRAY_VERTEX][k] or reference[Mesh.ARRAY_NORMAL][k] != newer[Mesh.ARRAY_NORMAL][k] or reference[Mesh.ARRAY_COLOR][k] != newer[Mesh.ARRAY_COLOR][k]:
				move = true
				focus[k] = vertices[k]
		if move:
			for j in 3:
				touched[indices[i+j]] = vertices[indices[i+j]]
	if focus.is_empty() or touched.size() <= focus.size():
		return _fail("Sculpted nasal bridge region missing")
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
			if depth < 3.0 or depth > 7.2 or incidence < 0.40 or not walker.is_on_floor() or not _readable(walker, camera, feet, head, depth):
				continue
			if incidence < 0.80 and incidence >= 0.75:
				continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			var rect := _jaw_rect(camera, shell, focus.values())
			var outer := _jaw_rect(camera, shell, touched.values())
			if rect.size.y <= 4.0 or rect.size.x <= 3.0 or not root.get_visible_rect().grow(-8).encloses(outer):
				continue
			var size := rect.get_area()
			if not found.has(mode) or size > found[mode][0]:
				if not _census and not accepted.has(mode):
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
	print("GSA_OTA_OLDER_BRIDGE_FRAMING ", JSON.stringify(found))
	unload_current_scene()
	for i in 4:
		await process_frame
	if (_census and found.size() != 2) or (not _census and accepted.size() != 2):
		return _fail("Need two normal walking camera views: " + str(found))
	print("GSA_OTA_OLDER_BRIDGE_FRAMING_PASS 2" if _census else "GSA_OTA_OLDER_BRIDGE_NATIVE_PASS 2")
	quit()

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
			print("GSA_OTA_OLDER_BRIDGE_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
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
		print("GSA_OTA_OLDER_BRIDGE_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Older bridge sculpt changed unrelated pixels: ", outside)
		return false
	if count < 14:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("older-bridge-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve older-bridge evidence ", path)
				return false
	print("GSA_OTA_OLDER_BRIDGE_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


func _scope() -> bool:
	for id in Human.HEADS.size():
		var shape: Vector4 = Human.HEADS[id]
		var old := Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id], true, true, true, true, true, true, false)
		var current := Face._painted_shell(shape.z, shape.w, id, COMPLEXIONS[id])
		if id != 1:
			if old != current: return false
			continue
		if old[Mesh.ARRAY_VERTEX].size() != current[Mesh.ARRAY_VERTEX].size(): return false
		for slot in Mesh.ARRAY_MAX:
			if slot not in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR] and old[slot] != current[slot]: return false
		var moved := 0
		var normals := 0
		var peak := 0.0
		for i in old[Mesh.ARRAY_VERTEX].size():
			var a: Vector3 = old[Mesh.ARRAY_VERTEX][i]
			var b: Vector3 = current[Mesh.ARRAY_VERTEX][i]
			if a != b:
				if a.x != b.x or a.y != b.y or a.z <= b.z or a.y <= .049 or a.y >= .085 or absf(a.x)>=.035:
					print("BAD_VERTEX ",a," ",b);return false
				moved += 1
				peak = maxf(peak,a.z-b.z)
			if old[Mesh.ARRAY_NORMAL][i] != current[Mesh.ARRAY_NORMAL][i]:
				if a.y<.022 or a.y>.104 or absf(a.x)>.060 or a.z>-.045:
					print("BAD_NORMAL ",a);return false
				normals += 1
			if old[Mesh.ARRAY_COLOR][i] != current[Mesh.ARRAY_COLOR][i] and a==b: return false
		print("BRIDGE_SCOPE_WITNESS ",moved," ",normals," ",peak)
		if moved != 4 or normals != 10 or not is_equal_approx(peak, 0.0055): return false
	return true

# The two fitted accessory banks include the face triangle key. That key
# changes for the older resident. Compare the original iris recipe on
# the still-exact lids, independently of the later enlarged iris art.
func _dependent_poses() -> bool:
	var eye := Human._read_eye_bank(Human.EYE_BANK_PATH)
	var brow := Human._read_brow_stroke_bank(Human.BROW_STROKE_BANK_PATH)
	var maker := Human.new()
	for row in eye:
		for index in row[5].size():
			var side: Array = row[5][index]
			# Compare the historical bridge witness with its historical
			# dock eyelid palette, without masking any geometry drift.
			if row[0] == 3:
				maker.face_id = row[0]
				maker.skin = row[1]
				var probe := Probe.new(row[4])
				var prior := maker._eyelid_sample_arrays(-1.0 if index == 0 else 1.0,
					row[2], row[3], probe, false)
				var current := maker._eyelid_sample_arrays(-1.0 if index == 0 else 1.0,
					row[2], row[3], probe)
				if var_to_bytes(current) != var_to_bytes(side[1]):
					return false
				for slot in Mesh.ARRAY_MAX:
					if slot != Mesh.ARRAY_COLOR and prior[slot] != current[slot]:
						return false
				side[1][Mesh.ARRAY_COLOR] = prior[Mesh.ARRAY_COLOR]
			for pose in side[3]:
				pose[1] = maker._round_iris_sample_arrays(pose[0],side[2],false)
	maker.add_child(maker._body)
	maker.add_child(maker._leg_rig)
	maker.free()
	for entry in [[eye, "3ba786228a64ca1ca72abce6c96190e62f63b5d7ef141ad27e4f9f0ab3ba6799"],
			[brow, "b3f6e8fa1cb75b071d1a5d3419c9750cf552edd27a7ff83956b1bf7a3cf0bd96"]]:
		var samples: Array = []
		if entry[0].size() != Human.HEADS.size():
			return false
		for row in entry[0]:
			samples.append([row[0], row[1], row[2], row[3], row[5]])
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes(samples))
		if digest.finish().hex_encode() != entry[1]:
			return false
	print("GSA_OTA_OLDER_BRIDGE_POSES_EXACT")
	return true

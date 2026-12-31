extends "res://tests/street_cast_review.gd"
## Compare the older resident’s fitted mature mouth on the identical face shell.
const Face = preload("res://street/street_face.gd")
const Human = preload("res://street/street_human.gd")
const FaceProbe = preload("res://street/face_skin_probe.gd")
const COMPLEXIONS := [Color("#a67f61"), Color("#ae8065"), Color("#825a4b"),
	Color("#b28465"), Color("#855942"), Color("#b79471")]

const VIEW := Vector2i(960, 540)
var _raster_diagnostics := 0
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
var _census := "--census-only" in OS.get_cmdline_user_args()
const ROUTE := [[KEY_D, 50], [KEY_W, 220], [0, 2300]]

func _run() -> void:
	if not _scope():
		return _fail("Older mouth scope did not preserve all six cast profiles")
	print("GSA_OTA_OLDER_MOUTH_SCOPE_PASS 4 21")
	if _scope_only:
		quit()
		return
	root.size = Vector2i(960, 540)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected normal Street focus")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(0) as Node3D
	var model := resident.get_node("StreetHuman")
	var camera := root.get_camera_3d()
	var shell := model.find_child("LipContour", true, false) as MeshInstance3D
	if shell == null or model.face_id != 1:
		return _fail("Ordinary older resident is missing")
	var live := shell.mesh as ArrayMesh
	var shape: Vector4 = Human.HEADS[1]
	var probe := FaceProbe.new(Face.mesh(shape.z, shape.w, 1, model.skin).get_faces())
	var reference: Array = model._lip_sample_arrays(probe, 0.0, true, false)
	var newer: Array = model._lip_sample_arrays(probe, 0.0)
	var stock_mesh := ArrayMesh.new()
	stock_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, reference)
	var expected := ArrayMesh.new()
	expected.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, newer)
	if expected.surface_get_arrays(0) != live.surface_get_arrays(0) or live.get_surface_count() != 1:
		return _fail("The ordinary walking resident is not using the prepared mouth")
	var touched: Array = []
	touched.append_array(Array(reference[Mesh.ARRAY_VERTEX]))
	touched.append_array(Array(newer[Mesh.ARRAY_VERTEX]))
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
			if model._smile_step != 0 or shell.mesh != live or depth < 3.0 or depth > 7.2 or incidence < 0.40 or not walker.is_on_floor() or not _readable(walker, camera, feet, head, depth):
				continue
			if incidence < 0.80 and incidence >= 0.75:
				continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			var rect := _jaw_rect(camera, shell, touched)
			var outer := rect
			if rect.size.y <= 1.0 or rect.size.x <= 3.0 or not root.get_visible_rect().grow(-8).encloses(outer):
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
	var street_id := current_scene.get_instance_id()
	RenderingServer.render_loop_enabled = true
	print("GSA_OTA_OLDER_MOUTH_FRAMING ", JSON.stringify(found))
	_key(KEY_ESCAPE,true)
	await scene_changed
	_key(KEY_ESCAPE,false)
	if current_scene == null or current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Normal Street exit did not return to Title")
	if not _census:
		await RenderingServer.frame_post_draw
		var quiet_until := Time.get_ticks_msec()+300
		while Time.get_ticks_msec()<quiet_until:
			await process_frame
	for i in 4: await process_frame
	if is_instance_id_valid(street_id):
		return _fail("Street did not unload")
	if (_census and found.size() != 2) or (not _census and accepted.size() != 2):
		return _fail("Need two normal walking camera views: " + str(found))
	print("GSA_OTA_OLDER_MOUTH_FRAMING_PASS 2" if _census else "GSA_OTA_OLDER_MOUTH_NATIVE_PASS 2")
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
			print("GSA_OTA_OLDER_MOUTH_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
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
		print("GSA_OTA_OLDER_MOUTH_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Older mouth changed unrelated pixels: ", outside)
		return false
	if count < 4:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("older-mouth-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve older-mouth evidence ", path)
				return false
	print("GSA_OTA_OLDER_MOUTH_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()


func _scope() -> bool:
	var h:=Human.new()
	h.add_child(h._body)
	h.add_child(h._leg_rig)
	var bank:=Human._read_lip_bank(Human.LIP_BANK_PATH)
	var checked:=0
	var changed:=0
	for id in Human.HEADS.size():
		h.face_id=id
		h.skin=COMPLEXIONS[id]
		var shape: Vector4 = Human.HEADS[id]
		var triangles:=Face.mesh(shape.z,shape.w,id,h.skin).get_faces()
		var full:=FaceProbe.new(triangles)
		var patch:=FaceProbe.new(h._face_fit_patch(triangles,0.012,0.045))
		for step in (1 if id==0 else Human.SMILE_STEPS+1):
			var amount:=float(step)/Human.SMILE_STEPS
			var probe:=full if step==0 else patch
			var stock:Array=h._lip_sample_arrays(probe,amount,true,false)
			var current:Array=h._lip_sample_arrays(probe,amount)
			var key:=[id,shape,h.skin,amount]
			if not bank.has(key) or bank[key]!=current or (id!=1 and current!=stock):
				h.free();return false
			if id==1:
				if current==stock or stock[Mesh.ARRAY_INDEX].size()!=270 or current[Mesh.ARRAY_INDEX].size()!=270:
					h.free();return false
				var width:=0.0
				for v: Vector3 in current[Mesh.ARRAY_VERTEX]:
					width=maxf(width,absf(v.x))
					if not v.is_finite() or v.y<0.015 or v.y>0.041 or absf(v.x)>0.0244:
						h.free();return false
				if absf(width-0.0214*(1.0+amount*0.135))>0.00012:
					h.free();return false
				changed+=1
			checked+=1
	h.free()
	return changed==4 and checked==21

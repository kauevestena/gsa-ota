extends "res://tests/street_cast_review.gd"
## Same cap geometry, ordinary walking, a quieter cuff instead of a shiny band.

const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274], [0, 1024]]
var _census := "--census-only" in OS.get_cmdline_user_args()
var _raster_diagnostics := 0


func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("The normal Street button lost title focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(2) as Node3D
	var model := resident.get_node("StreetHuman")
	var cap := model.find_child("FoldedKnitCap", true, false) as MeshInstance3D
	var camera := root.get_camera_3d()
	if cap == null or model.outfit_id != "dock worker" or camera == null:
		return _fail("The original dock worker or walking camera is missing")
	var live := cap.mesh as ArrayMesh
	var authored: Array = model._dock_knit_arrays()
	var stock: Array = model._dock_knit_arrays(false)
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock)
	var baked := live.surface_get_arrays(0)
	var ref := reference.surface_get_arrays(0)
	var diff := 0
	for channel in Mesh.ARRAY_MAX:
		if channel != Mesh.ARRAY_COLOR and baked[channel] != ref[channel]:
			return _fail("Matte knit changed geometry or another mesh channel")
	var vertex: PackedVector3Array = authored[Mesh.ARRAY_VERTEX]
	var current_color: PackedColorArray = baked[Mesh.ARRAY_COLOR]
	var previous_color: PackedColorArray = ref[Mesh.ARRAY_COLOR]
	for i in vertex.size():
		if current_color[i] == previous_color[i]:
			continue
		if vertex[i].y < 0.120 or vertex[i].y > 0.163 \
				or current_color[i].get_luminance() >= previous_color[i].get_luminance() \
				or current_color[i].a != previous_color[i].a:
			return _fail("Matte knit changed vertices beyond the original rolled cuff")
		diff += 1
	if diff != 48 or live.get_faces() != reference.get_faces():
		return _fail("The matte cuff must preserve the original geometry and change only 48 colors")
	print("GSA_OTA_MATTE_KNIT_SCOPE_PASS 48")
	if not _census and DisplayServer.get_name() == "headless":
		return _fail("The native knit cuff check needs a graphical renderer")
	RenderingServer.render_loop_enabled = false
	var hit := {"front": false, "oblique": false}
	var tick := 0
	var accepted := false
	for leg: Array in ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for step in leg[1]:
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0.0, 0.04, 0.0))
			var head: Vector3 = model.to_global(Vector3(0.0, 1.72, 0.0))
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			var facing := (-resident.global_basis.z).dot(feet.direction_to(camera.global_position))
			if depth < 5.20 or depth > 10.25 or facing < 0.41 or not walker.is_on_floor() \
					or not _readable(walker, camera, feet, head, depth):
				continue
			var label := "front" if facing >= 0.73 else "oblique"
			if hit[label]:
				continue
			var crop := Rect2()
			for x: float in [-0.098, 0.098]:
				for y: float in [0.120, 0.164]:
					for z: float in [-0.102, 0.108]:
						var v: Vector3 = model._head_pivot.to_global(Vector3(x, y, z))
						var p := camera.unproject_position(v)
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if crop.size.x < 9.0 or crop.size.y < 2.0 or not root.get_visible_rect().grow(-8).encloses(crop):
				continue
			if _census:
				print("GSA_OTA_MATTE_KNIT_FRAME ", JSON.stringify([tick, label, depth, facing, str(crop)]))
				hit[label] = true
			else:
				hit[label] = _draw_compare(cap, live, reference, Rect2i(crop.grow(6)), label, tick)
			if hit.front and hit.oblique:
				accepted = true
				break
		if key != 0:
			_key(key, false)
		if accepted:
			break
	cap.mesh = live
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not accepted:
		return _fail("Need two visible rolled-cuff comparisons from the ordinary walking route: " + str(hit))
	print("GSA_OTA_MATTE_KNIT_FRAMING_PASS 2" if _census else "GSA_OTA_MATTE_KNIT_NATIVE_PASS 2")
	quit(0)


func _draw_compare(cap: MeshInstance3D, live: ArrayMesh, stock: ArrayMesh,
		crop: Rect2i, label: String, tick: int) -> bool:
	cap.mesh = stock
	var a := _pixels()
	cap.mesh = live
	var b := _pixels()
	cap.mesh = stock
	var aa := _pixels()
	cap.mesh = live
	if a.is_empty() or a.size() != b.size() or a != aa:
		if _raster_diagnostics < 12:
			_raster_diagnostics += 1
			print("GSA_OTA_MATTE_KNIT_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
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
		print("GSA_OTA_MATTE_KNIT_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Knit cuff changed unrelated pixels: ", outside)
		return false
	if count < 12:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("matte-knit-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve matte-knit evidence ", path)
				return false
	print("GSA_OTA_MATTE_KNIT_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()

extends "res://tests/street_cast_review.gd"
## Same fitted facial mesh, softer upper-lip shading through ordinary walking.

const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274], [0, 1024]]
var _census := "--census-only" in OS.get_cmdline_user_args()
var _scope_only := "--geometry-only" in OS.get_cmdline_user_args()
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
	var camera := root.get_camera_3d()
	if model.outfit_id != "dock worker" or camera == null:
		return _fail("Original dock worker or walking camera is missing")
	var cap := model.find_child("DockStubble", true, false) as MeshInstance3D
	if cap == null or not cap.has_meta("painted_on_skin"):
		return _fail("The original dock worker must have one fitted stubble strip")
	var live := cap.mesh as ArrayMesh
	if live.get_surface_count() != 1:
		return _fail("Stubble must retain one surface")
	var candidate_paint := cap.material_override
	var stock := live.surface_get_arrays(0)
	var colors: PackedColorArray = stock[Mesh.ARRAY_COLOR]
	var positions: PackedVector3Array = stock[Mesh.ARRAY_VERTEX]
	var shades := {}
	for i in positions.size():
		shades[colors[i]] = true
	if positions.size() != 78 or shades.size() < 10:
		return _fail("The unchanged strip needs fitted, non-flat pigment")
	stock[Mesh.ARRAY_COLOR] = null
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock)
	var original_paint: Material = model._material(model.skin.lerp(model.hair, 0.45))
	if reference.get_faces() != live.get_faces():
		return _fail("Stock reconstruction changed the original fitted positions")
	print("GSA_OTA_DOCK_STUBBLE_SCOPE_PASS 78")
	if _scope_only:
		unload_current_scene()
		quit()
		return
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
			if depth < 3.4 or depth > 7.1 or facing < 0.41 or not walker.is_on_floor() \
					or not _readable(walker, camera, feet, head, depth):
				continue
			if facing < 0.80 and facing >= 0.73:
				continue
			var label := "front" if facing >= 0.80 else "oblique"
			if hit[label]:
				continue
			var crop := Rect2()
			for vertex in positions:
				var point := camera.unproject_position(cap.to_global(vertex))
				crop = Rect2(point, Vector2.ONE) if crop == Rect2() else crop.expand(point)
			if crop.size.x < 6.0 or crop.size.y < 1.6 or not root.get_visible_rect().grow(-8).encloses(crop):
				continue
			if _census:
				print("GSA_OTA_DOCK_STUBBLE_FRAME ", JSON.stringify([tick, label, depth, facing, str(crop)]))
				hit[label] = true
			else:
				hit[label] = _draw_compare(cap, live, reference, candidate_paint, original_paint, Rect2i(crop.grow(2)), label, tick)
			if hit.front and hit.oblique:
				accepted = true
				break
		if key != 0:
			_key(key, false)
		if accepted:
			break
	cap.mesh = reference
	cap.material_override = original_paint
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not accepted:
		return _fail("Need two visible upper-lip shading comparisons from the ordinary walking route: " + str(hit))
	print("GSA_OTA_DOCK_STUBBLE_FRAMING_PASS 2" if _census else "GSA_OTA_DOCK_STUBBLE_NATIVE_PASS 2")
	quit(0)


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
			print("GSA_OTA_DOCK_STUBBLE_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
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
		print("GSA_OTA_DOCK_STUBBLE_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Stubble changed unrelated pixels: ", outside)
		return false
	if count < 4:
		return false
	var save_to := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if not save_to.is_empty():
		var format := Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8
		for pair in [["before", a], ["after", b]]:
			var image := Image.create_from_data(VIEW.x, VIEW.y, false, format, pair[1])
			var path: String = save_to.path_join("dock-stubble-" + label + "-" + pair[0] + ".png")
			if image.save_png(path) != OK:
				printerr("Could not preserve dock-stubble evidence ", path)
				return false
	print("GSA_OTA_DOCK_STUBBLE_RASTER ", JSON.stringify([tick, label, count, outside]))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()

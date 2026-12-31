extends "res://tests/street_cast_review.gd"

const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 600], [KEY_W, 90], [0, 1300]]
var _census := "--census-only" in OS.get_cmdline_user_args()

func _run() -> void:
	root.size = VIEW
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected normal Street focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var model := current_scene.get_node("Pedestrians").get_child(1).get_node("StreetHuman") as Node3D
	var lens := model.find_child("CommuterGlassesLenses", true, false) as MeshInstance3D
	var camera := root.get_camera_3d()
	if lens == null or model.face_id != 2 or model.outfit_id != "crossbody commuter":
		return _fail("Ordinary commuter clear lenses missing")
	var appearances := current_scene.find_children("CommuterGlassesLenses", "MeshInstance3D", true, false)
	var mat := lens.material_override as StandardMaterial3D
	if appearances.size() != 1 or lens.mesh.get_surface_count() != 1 or lens.mesh.get_faces().size() != 48 or mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA or mat.depth_draw_mode != BaseMaterial3D.DEPTH_DRAW_DISABLED or not mat.vertex_color_use_as_albedo or lens.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return _fail("Clear lenses must use only one commuter mesh; no shadows or depth writes")
	var arrays := lens.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var left := 0
	var right := 0
	var min_alpha := 1.0
	var max_alpha := 0.0
	for i in points.size():
		var p := points[i]
		var radius := Vector2((absf(p.x)-0.034)/0.022, (p.y-0.088)/0.014).length()
		if radius >= 0.91 or absf(p.z - (-0.099 + absf(p.x)*0.19 + 0.001)) > 0.00001:
			return _fail("Lens protrudes outside existing rim")
		left += int(p.x < 0.0)
		right += int(p.x > 0.0)
		min_alpha = minf(min_alpha, colors[i].a)
		max_alpha = maxf(max_alpha, colors[i].a)
	if left != right or min_alpha < 0.03 or max_alpha > 0.17 or max_alpha - min_alpha < 0.10:
		return _fail("Two matching clear lens profiles with subtle upper sheen required")
	print("GSA_OTA_COMMUTER_GLASSES_LENSES_SCOPE_PASS 16")
	if "--geometry-only" in OS.get_cmdline_user_args():
		unload_current_scene()
		for i in 4: await process_frame
		quit()
		return
	RenderingServer.render_loop_enabled = false
	var hits := {}
	var tick := 0
	for leg: Array in ROUTE:
		if leg[0] != 0: _key(leg[0], true)
		for _i in leg[1]:
			await physics_frame
			tick += 1
			var feet: Vector3 = model.to_global(Vector3(0, 0.04, 0))
			var head: Vector3 = model.to_global(Vector3(0, 1.72, 0))
			var depth := -(camera.global_transform.affine_inverse()*feet).z
			var incidence := (-lens.global_basis.z.normalized()).dot(lens.global_position.direction_to(camera.global_position))
			if depth < 3.0 or depth > 5.0 or incidence < 0.40 or not walker.is_on_floor() or not _readable(walker, camera, feet, head, depth): continue
			if incidence >= 0.75 and incidence < 0.80: continue
			var mode := "front" if incidence >= 0.80 else "oblique"
			if hits.has(mode): continue
			var rect := Rect2(camera.unproject_position(lens.to_global(points[0])), Vector2.ZERO)
			for p in points: rect = rect.expand(camera.unproject_position(lens.to_global(p)))
			if rect.size.x < 8 or rect.size.y < 2 or not root.get_visible_rect().grow(-8).encloses(rect): continue
			if _census:
				print("GSA_OTA_COMMUTER_GLASSES_LENSES_FRAMING ", JSON.stringify([tick,mode,depth,incidence,str(rect)]))
				hits[mode] = true
			elif _compare(lens, Rect2i(rect.grow(3)), mode, tick, depth):
				hits[mode] = true
			if hits.size() == 2: break
		if leg[0] != 0: _key(leg[0], false)
		if hits.size() == 2: break
	lens.visible = true
	RenderingServer.render_loop_enabled = true
	if hits.size() != 2: return _fail("Need front and oblique lens evidence")
	var street_id := current_scene.get_instance_id()
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene.scene_file_path != "res://Title.tscn": return _fail("Ordinary exit missing")
	if not _census:
		await RenderingServer.frame_post_draw
		var stop := Time.get_ticks_msec()+300
		while Time.get_ticks_msec() < stop: await process_frame
	for i in 4: await process_frame
	if is_instance_id_valid(street_id): return _fail("Street did not retire")
	print("GSA_OTA_COMMUTER_GLASSES_LENSES_FRAMING_PASS 2" if _census else "GSA_OTA_COMMUTER_GLASSES_LENSES_NATIVE_PASS 2")
	quit.call_deferred()

func _compare(lens: MeshInstance3D, crop: Rect2i, mode: String, tick: int, depth: float) -> bool:
	lens.visible = false
	var a := _pixels()
	lens.visible = true
	var b := _pixels()
	lens.visible = false
	var again := _pixels()
	lens.visible = true
	if a.is_empty() or a.size() != b.size() or a != again: return false
	var channels := a.size()/(VIEW.x*VIEW.y)
	var strong := 0
	var outside := 0
	for i in VIEW.x*VIEW.y:
		var off := i*channels
		var delta := maxi(absi(a[off]-b[off]), maxi(absi(a[off+1]-b[off+1]), absi(a[off+2]-b[off+2])))
		if delta == 0: continue
		if not crop.has_point(Vector2i(i%VIEW.x, i/VIEW.x)): outside += 1
		elif delta >= 3: strong += 1
	if outside != 0 or strong < 4: return false
	var folder := OS.get_environment("GSA_OTA_STREET_CAPTURE")
	if folder.is_empty(): return false
	for pair in [["before",a], ["after",b]]:
		var im := Image.create_from_data(VIEW.x,VIEW.y,false,Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8,pair[1])
		if im.save_png(folder.path_join("commuter-lenses-"+mode+"-"+pair[0]+".png")) != OK: return false
	print("GSA_OTA_COMMUTER_GLASSES_LENSES_RGB ", JSON.stringify([tick,mode,depth,strong,outside]))
	return true

func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()

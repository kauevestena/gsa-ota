extends "res://tests/street_cast_review.gd"
## Compare the canvas pocket loft on the existing dock worker in ordinary walking views.

const Painter = preload("res://street/street_wardrobe_painter.gd")
const Wardrobe = preload("res://street/street_wardrobe.gd")
const VIEW := Vector2i(960, 540)
const ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274], [0, 1024]]
var _census := "--census-only" in OS.get_cmdline_user_args()
var _raster_diagnostics := 0


func _run() -> void:
	var jackets := [Color("#795445"), Color("#536267"), Color("#735049"), Color("#3a625d"), Color("#585e53")]
	var keys: Array = [[Wardrobe.cloth_tone(Color.WHITE, 0, true), 0, true]]
	for look in jackets.size():
		keys.append([Wardrobe.cloth_tone(jackets[look], look, false), look, false])
	for key in keys:
		if key[1] == 2 and not key[2]:
			continue
		if Painter._paint_torso(key[0], key[1], key[2], true, true, true, true, true, false).get_data() != Painter._paint_torso(key[0], key[1], key[2]).get_data():
			return _fail("Unrelated stock torso changed")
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
	var torso := model.find_child("StreetTorso", true, false) as MeshInstance3D
	var camera := root.get_camera_3d()
	if torso == null or model.outfit_id != "dock worker" or camera == null:
		return _fail("The original dock worker or walking camera is missing")
	var live := torso.material_override as StandardMaterial3D
	if live == null or live.albedo_texture == null or torso.get_active_material(0) != live:
		return _fail("Live apron texture is missing")
	var base := Wardrobe.cloth_tone(model.jacket, 2, false)
	var old_pixels := Painter._paint_torso(base, 2, false, true, true, true, true, true, false)
	var new_pixels := live.albedo_texture.get_image()
	if new_pixels.get_data() != Painter._paint_torso(base, 2, false).get_data():
		return _fail("The stock baked apron differs from its procedural receipt")
	var diff := 0
	for y in 96:
		for x in 96:
			if old_pixels.get_pixel(x, y) == new_pixels.get_pixel(x, y):
				continue
			if x < 65 or x > 78 or y < 45 or y > 53:
				return _fail("The material changed outside the sewn pocket interior")
			diff += 1
	if diff != 68:
		return _fail("The stock webbing changed " + str(diff) + " texels, expected 68")
	print("GSA_OTA_DOCK_POCKET_LOFT_SCOPE_PASS ", diff)
	var reference := live.duplicate() as StandardMaterial3D
	reference.albedo_texture = ImageTexture.create_from_image(old_pixels)
	if not _census and DisplayServer.get_name() == "headless":
		return _fail("The native torso check needs a graphical renderer")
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
			for x: float in [-0.28, 0.28]:
				for y: float in [0.80, 1.57]:
					for z: float in [-0.25, 0.25]:
						var v: Vector3 = model.to_global(Vector3(x, y, z))
						var p := camera.unproject_position(v)
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if crop.size.x < 20.0 or crop.size.y < 28.0:
				continue
			if _census:
				print("GSA_OTA_DOCK_POCKET_LOFT_FRAME ", JSON.stringify([tick, label, depth, facing, str(crop)]))
				hit[label] = true
			else:
				hit[label] = _draw_compare(torso, live, reference, Rect2i(crop.grow(6)), label, tick)
			if hit.front and hit.oblique:
				accepted = true
				break
		if key != 0:
			_key(key, false)
		if accepted:
			break
	torso.material_override = live
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not accepted:
		return _fail("Need two visible apron comparisons from the normal route: " + str(hit))
	print("GSA_OTA_DOCK_POCKET_LOFT_FRAMING_PASS 2" if _census else "GSA_OTA_DOCK_POCKET_LOFT_NATIVE_PASS 2")
	quit(0)


func _draw_compare(mesh: MeshInstance3D, live: StandardMaterial3D, stock: StandardMaterial3D,
		crop: Rect2i, label: String, tick: int) -> bool:
	mesh.material_override = stock
	var a := _pixels()
	mesh.material_override = live
	var b := _pixels()
	mesh.material_override = stock
	var aa := _pixels()
	mesh.material_override = live
	if a.is_empty() or a.size() != b.size() or a != aa:
		if _raster_diagnostics < 12:
			_raster_diagnostics += 1
			print("GSA_OTA_DOCK_POCKET_LOFT_REPEAT ", JSON.stringify([tick, label, a.size(), b.size(), a == aa]))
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
		print("GSA_OTA_DOCK_POCKET_LOFT_COMPARE ", JSON.stringify([tick, label, count, outside, str(crop)]))
	if outside > 0:
		printerr("Apron texture changed unrelated pixels: ", outside)
		return false
	if count >= 6:
		var folder := OS.get_environment("GSA_OTA_STREET_CAPTURE")
		if folder.is_empty():
			return false
		for pair in [["before", a], ["after", b]]:
			var img := Image.create_from_data(VIEW.x, VIEW.y, false, Image.FORMAT_RGBA8 if channels == 4 else Image.FORMAT_RGB8, pair[1])
			if img.save_png(folder.path_join("dock-pocket-"+label+"-"+pair[0]+".png")) != OK:
				return false
		print("GSA_OTA_DOCK_POCKET_LOFT_RASTER ", JSON.stringify([tick, label, count, outside]))
	return count >= 6


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var img := root.get_texture().get_image()
	return img.get_data() if img != null and img.get_size() == VIEW else PackedByteArray()

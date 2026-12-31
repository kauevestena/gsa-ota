extends "res://tests/track_arm_swing_smoke.gd"
## Compare the satin pocket folds on a normal animated jacket, not a posed model.
const Painter = preload("res://street/street_wardrobe_painter.gd")
const Wardrobe = preload("res://street/street_wardrobe.gd")
const ROUTES := [
	[[KEY_D, 445], [KEY_W, 520], [0, 900], [KEY_A, 82], [KEY_S, 90], [0, 1500]],
	[[KEY_D, 440], [KEY_W, 42], [0, 3900]],
]
var _evidence_dir := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _hits := {"front": false, "oblique": false}


func _run() -> void:
	root.size = VIEW
	if not _framing and DisplayServer.get_name() == "headless":
		return _fail("The track pocket comparison requires a native renderer")
	for route: Array in ROUTES:
		var valid := await _observe_pockets(route)
		RenderingServer.render_loop_enabled = true
		if valid and not _framing:
			valid = await _finish_footstep_mix()
		unload_current_scene()
		for i in 4:
			await process_frame
		if not _framing:
			await RenderingServer.frame_post_draw
			await process_frame
		if not valid:
			return _fail("The track jacket surface did not match the atlas scope")
		if _hits.front and _hits.oblique:
			break
	if not _hits.front or not _hits.oblique:
		return _fail("Need visible front and oblique track pockets from the ordinary walking camera: " + str(_hits))
	print("GSA_OTA_TRACK_POCKET_FOLD_FRAMING_PASS 2" if _framing else "GSA_OTA_TRACK_POCKET_FOLD_NATIVE_PASS 2")
	quit.call_deferred(0)


func _observe_pockets(route: Array) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	if current_scene == null or current_scene.scene_file_path == "res://Title.tscn":
		await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var resident := current_scene.get_node("Pedestrians").get_child(3) as Node3D
	var model := resident.get_node("StreetHuman")
	var torso := model.find_child("StreetTorso", true, false) as MeshInstance3D
	if torso == null or model.outfit_id != "track jacket":
		return false
	var camera := root.get_camera_3d()
	var live := torso.material_override as StandardMaterial3D
	var tone := Wardrobe.cloth_tone(model.jacket, 3, false)
	var previous := Painter._paint_torso(tone, 3, false, true, true, false)
	var current := live.albedo_texture.get_image()
	if current.get_data() != Painter._paint_torso(tone, 3, false).get_data() or not _scope(previous, current):
		return false
	var stock := live.duplicate() as StandardMaterial3D
	stock.albedo_texture = ImageTexture.create_from_image(previous)
	RenderingServer.render_loop_enabled = false
	var tick := 0
	for leg: Array in route:
		if leg[0] != 0:
			_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
			tick += 1
			if tick % 3 != 0 or root.get_camera_3d() != camera or not walker.is_on_floor():
				continue
			var feet: Vector3 = model.to_global(Vector3.UP * 0.04)
			var head: Vector3 = model.to_global(Vector3.UP * 1.72)
			var depth := -(camera.global_transform.affine_inverse() * feet).z
			var front := (-resident.global_basis.z).dot(feet.direction_to(camera.global_position))
			if depth < 3.75 or depth > 7.1 or front < 0.47 or not _readable(walker, camera, feet, head, depth):
				continue
			var label := "front" if front >= 0.76 else "oblique"
			if _hits[label]:
				continue
			var crop := Rect2()
			for x: float in [-0.25, 0.25]:
				for y: float in [0.82, 1.35]:
					for z: float in [-0.25, 0.20]:
						var v: Vector3 = model.to_global(Vector3(x, y, z))
						var p := camera.unproject_position(v)
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if crop.size.x < 24.0 or crop.size.y < 25.0 or not root.get_visible_rect().grow(-14.0).encloses(crop):
				continue
			var witness := [tick, label, depth, front, crop.size.x, crop.size.y]
			if _framing:
				print("GSA_OTA_TRACK_POCKET_FOLD_VIEW ", JSON.stringify(witness))
				_hits[label] = true
			else:
				_hits[label] = _compare(torso, stock, live, Rect2i(crop.grow(6.0)), witness, label)
			if _hits.front and _hits.oblique:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if _hits.front and _hits.oblique:
			break
	return torso.material_override == live


func _scope(a: Image, b: Image) -> bool:
	var changed := 0
	for x in 96:
		for y in 96:
			if a.get_pixel(x, y) == b.get_pixel(x, y):
				continue
			var stitch := floori(float(y - 64) * 0.43)
			if y >= 64 and y < 77 and ((x >= 62 - stitch and x <= 64 - stitch)
					or (x >= 79 + stitch and x <= 81 + stitch)):
				return false
			if x < 49 or y < 62 or y >= 80:
				return false
			var t := clampf(float(y - 64) / 12.0, 0.0, 1.0)
			var distance := absf(float(x) + 0.5 - 72.0) - (10.5 + 5.0 * t)
			if distance <= -5.8 or distance >= 4.2:
				return false
			changed += 1
	if changed < 160:
		return false
	print("GSA_OTA_TRACK_POCKET_FOLD_ATLAS_PASS ", changed)
	return true


func _compare(mesh: MeshInstance3D, stock: StandardMaterial3D, live: StandardMaterial3D,
		crop: Rect2i, witness: Array, label: String) -> bool:
	mesh.material_override = stock
	var before := _snapshot()
	mesh.material_override = live
	var after := _snapshot()
	mesh.material_override = stock
	var repeat := _snapshot()
	mesh.material_override = live
	if before == null or after == null or repeat == null:
		return false
	var a := before.get_data()
	var b := after.get_data()
	if a.is_empty() or a.size() != b.size() or a != repeat.get_data():
		return false
	var changed := 0
	var outside := 0
	var peak := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta == 0:
			continue
		if not crop.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			outside += 1
		if delta >= 4:
			changed += 1
		peak = maxi(peak, delta)
	if outside > 0 or changed < 12 or peak < 6:
		return false
	if not _evidence_dir.is_empty():
		if before.save_png(_evidence_dir.path_join("track-pocket-" + label + "-previous.png")) != OK \
				or after.save_png(_evidence_dir.path_join("track-pocket-" + label + "-current.png")) != OK:
			return false
	print("GSA_OTA_TRACK_POCKET_FOLD_RASTER ", JSON.stringify(witness + [changed, outside, peak]))
	return true


func _snapshot() -> Image:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image if image != null and image.get_size() == VIEW else null

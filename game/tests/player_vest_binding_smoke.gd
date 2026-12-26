extends "res://tests/street_cast_review.gd"
const W = preload("res://street/street_wardrobe.gd")
const Painter = preload("res://street/street_wardrobe_painter.gd")
const Human = preload("res://street/street_human.gd")
const VIEW := Vector2i(960, 540)
const ROUTE := [
	[KEY_D, 82], [KEY_W, 408], [KEY_S, 396], [KEY_D, 432], [KEY_W, 476],
]
var _framing := "--framing-only" in OS.get_cmdline_user_args()
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _run() -> void:
	root.size = VIEW
	if not _framing and DisplayServer.get_name() == "headless":
		return _fail("Native vest evidence requires a renderer")
	var tone := W.cloth_tone(Color.WHITE, 0, true)
	# Keep the later pocket fold enabled in both compared atlases;
	# separately verify the exact pre-pocket historical binding stock.
	var historical := Painter._paint_torso(tone, 0, true, true, true, true, true, true, true, false, false, true, true, false)
	var previous := Painter._paint_torso(tone, 0, true, true, true, true, true, true, true, false, true)
	var historical_stock := Painter._paint_torso(tone, 0, true, true, true, true, true, true, true, false, true, true, true, false)
	var current := W._read_torso_template(tone, 0, true)
	if current == null or current.get_data() != Painter._paint_torso(tone, 0, true).get_data() \
			or not _paint_scope(previous, current, historical, historical_stock):
		return _fail("Binding coverage escaped the upper garment edge")
	var stock := ImageTexture.create_from_image(previous)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street entry did not have ordinary keyboard focus")
	_key(KEY_ENTER, true)
	await process_frame
	_key(KEY_ENTER, false)
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var model := walker._avatar as Human
	var torso := model._body.get_node("StreetTorso") as MeshInstance3D
	var finish := torso.material_override as StandardMaterial3D
	if not model.surveyor or finish == null or finish.albedo_texture == null:
		return _fail("Expected the production survey vest")
	var actual := finish.albedo_texture
	finish = finish.duplicate()
	torso.material_override = finish
	var camera := root.get_camera_3d()
	var sunny := Vector3.ZERO
	for node in current_scene.get_children():
		if node is DirectionalLight3D and node.shadow_enabled:
			sunny = node.global_basis.z
			break
	if sunny == Vector3.ZERO:
		return _fail("No original city sun")
	var hits := {"sun": false, "shade": false}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for key: Array in ROUTE:
		if hits.sun and hits.shade:
			break
		_key(key[0], true)
		for i in key[1]:
			await physics_frame
			tick += 1
			if tick % 9 != 0 or not walker.is_on_floor() or camera != root.get_camera_3d():
				continue
			var shoulder := model._body.to_global(Vector3(0.0, 1.33, 0.145))
			var outward := model._body.global_basis.z.normalized()
			var depth := -(camera.global_transform.affine_inverse() * shoulder).z
			if depth < 3.0 or depth > 7.0 or outward.dot(shoulder.direction_to(camera.global_position)) < 0.6:
				continue
			# Require the same sun-facing cloth in both comparisons. Only
			# actual scene obstruction counts for the shade witness.
			var incidence := sunny.dot(outward)
			if incidence <= 0.16:
				continue
			var query := PhysicsRayQueryParameters3D.create(shoulder, shoulder + sunny * 42.0)
			query.exclude = [walker.get_rid()]
			var light := "sun" if walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else "shade"
			if hits[light]:
				continue
			var crop := Rect2()
			for x: float in [-0.31, 0.31]:
				for y: float in [1.12, 1.50]:
					for z: float in [-0.20, 0.20]:
						var p := camera.unproject_position(model._body.to_global(Vector3(x, y, z)))
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if not root.get_visible_rect().grow(-12).encloses(crop) or crop.size.x < 14.0:
				continue
			var witness: Array = [tick, light, depth, crop.size.x, crop.size.y, incidence]
			if _framing:
				print("GSA_OTA_PLAYER_VEST_BINDING_VIEW ", JSON.stringify(witness))
				hits[light] = true
			else:
				hits[light] = _compare(finish, stock, actual, Rect2i(crop.grow(4)), witness, light)
			if hits.sun and hits.shade:
				break
		_key(key[0], false)
	RenderingServer.render_loop_enabled = true
	if not hits.sun or not hits.shade:
		return _fail("The real walking route did not show the shoulder binding in sun and shade")
	if not _framing:
		var step_player := walker._footsteps as AudioStreamPlayer3D
		var deadline := Time.get_ticks_msec() + 800
		while step_player.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if step_player.playing:
			return _fail("The final footstep did not finish mixing")
		var until := Time.get_ticks_msec() + maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
		while Time.get_ticks_msec() < until:
			OS.delay_msec(4)
			await process_frame
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _framing:
		await RenderingServer.frame_post_draw
	print("GSA_OTA_PLAYER_VEST_BINDING_FRAMING_PASS 2" if _framing else "GSA_OTA_PLAYER_VEST_BINDING_NATIVE_PASS 2")
	quit.call_deferred(0)


func _paint_scope(stock: Image, current: Image, historical: Image, historical_stock: Image) -> bool:
	for pair in [[historical, "4c631a9427c73e98c798da51d2343d498014ed3d6c78c6d4326e29dd84a0c7d1"],
		[historical_stock, "ccd15cb566ae0866b21c934918466b57a884425df5cd65d23cf21ad669610ec4"]]:
		var digest := HashingContext.new()
		if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(pair[0].get_data()) != OK \
				or digest.finish().hex_encode() != pair[1]:
			return false
	var changed := 0
	for x in 96:
		for y in 96:
			if stock.get_pixel(x,y) == current.get_pixel(x,y):
				continue
			var side := minf(float(posmod(x, 48)), float(posmod(-x, 48)))
			var seam := side - (2.0 + 9.0 * (1.0 - smoothstep(15.0, 44.0, y)))
			if x >= 56 and x < 88 and y < 35:
				seam = minf(seam, absf(x - 72.0) - maxf(0.0, 11.0 * (1.0 - smoothstep(7.0, 35.0, y))))
			if y < 6 or y >= 46 or absf(seam) >= 1.5:
				return false
			changed += 1
	if changed < 40:
		return false
	print("GSA_OTA_PLAYER_VEST_BINDING_ATLAS_PASS ", changed)
	return true


func _compare(finish: StandardMaterial3D, stock: Texture2D, actual: Texture2D, crop: Rect2i,
		witness: Array, group: String) -> bool:
	finish.albedo_texture = stock
	var a := _pixels()
	finish.albedo_texture = actual
	var b := _pixels()
	finish.albedo_texture = stock
	var aa := _pixels()
	finish.albedo_texture = actual
	if a.is_empty() or a.size() != b.size() or a != aa:
		return false
	var stride := a.size() / (VIEW.x * VIEW.y)
	var count := 0
	var peak := 0
	for i in VIEW.x * VIEW.y:
		var at := i * stride
		var delta := maxi(absi(a[at] - b[at]), maxi(absi(a[at+1] - b[at+1]), absi(a[at+2] - b[at+2])))
		if delta == 0:
			continue
		if not crop.has_point(Vector2i(i % VIEW.x, i / VIEW.x)):
			return false
		count += 1
		peak = maxi(peak, delta)
	if count < 8 or peak < 5:
		return false
	if not _capture.is_empty():
		var fmt := Image.FORMAT_RGBA8 if stride == 4 else Image.FORMAT_RGB8
		var out := _capture.path_join("player-vest-binding-" + group)
		if Image.create_from_data(VIEW.x, VIEW.y, false, fmt, a).save_png(out + "-before.png") != OK \
				or Image.create_from_data(VIEW.x, VIEW.y, false, fmt, b).save_png(out + "-after.png") != OK:
			return false
	witness.append_array([count, 0, peak])
	print("GSA_OTA_PLAYER_VEST_BINDING_RASTER ", JSON.stringify(witness))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()

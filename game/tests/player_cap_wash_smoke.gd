extends "res://tests/street_cast_review.gd"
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
		return _fail("Native cap evidence requires a renderer")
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
	var cap := model._head_pivot.get_node("Headwear/PanelFieldCap") as MeshInstance3D
	if not model.surveyor or cap == null or cap.mesh.get_surface_count() != 1:
		return _fail("Expected the stock production player cap")
	var stock := ArrayMesh.new()
	var actual := cap.mesh as ArrayMesh
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, model._field_cap_arrays(false))
	var old_arrays := stock.surface_get_arrays(0)
	var live_arrays := actual.surface_get_arrays(0)
	if not _paint_scope(old_arrays, live_arrays):
		return _fail("The cap wash changed more than the crown paint")
	var vertices: PackedVector3Array = live_arrays[Mesh.ARRAY_VERTEX]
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
			var spot := cap.to_global(Vector3(0.0, 0.228, 0.012))
			var depth := -(camera.global_transform.affine_inverse() * spot).z
			if depth < 3.0 or depth > 7.0:
				continue
			var query := PhysicsRayQueryParameters3D.create(spot, spot + sunny * 42.0)
			query.exclude = [walker.get_rid()]
			var light := "sun" if walker.get_world_3d().direct_space_state.intersect_ray(query).is_empty() else "shade"
			if hits[light]:
				continue
			var crop := Rect2()
			for local in vertices:
				if local.y < 0.159 or absf(local.z) > 0.1:
					continue
				var p := camera.unproject_position(cap.to_global(local))
				crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if not root.get_visible_rect().grow(-12).encloses(crop) or crop.size.x < 16.0 or crop.size.y < 8.0:
				continue
			var witness: Array = [tick, light, depth, crop.size.x, crop.size.y]
			if _framing:
				print("GSA_OTA_PLAYER_CAP_WASH_VIEW ", JSON.stringify(witness))
				hits[light] = true
			else:
				hits[light] = _compare(cap, stock, actual, Rect2i(crop.grow(4)), witness, light)
			if hits.sun and hits.shade:
				break
		_key(key[0], false)
	RenderingServer.render_loop_enabled = true
	if not hits.sun or not hits.shade:
		return _fail("The real walking route did not show the cap crown in sun and shade")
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
	print("GSA_OTA_PLAYER_CAP_WASH_FRAMING_PASS 2" if _framing else "GSA_OTA_PLAYER_CAP_WASH_NATIVE_PASS 2")
	quit.call_deferred(0)


func _paint_scope(stock: Array, current: Array) -> bool:
	for slot in stock.size():
		if slot != Mesh.ARRAY_COLOR and var_to_bytes(stock[slot]) != var_to_bytes(current[slot]):
			return false
	var changed := 0
	var vertices: PackedVector3Array = current[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		if stock[Mesh.ARRAY_COLOR][i] == current[Mesh.ARRAY_COLOR][i]:
			continue
		if vertices[i].y < 0.159:
			return false
		changed += 1
	print("GSA_OTA_PLAYER_CAP_WASH_MESH_SCOPE ", changed)
	return changed == 72


func _compare(cap: MeshInstance3D, stock: ArrayMesh, actual: ArrayMesh, crop: Rect2i,
		witness: Array, group: String) -> bool:
	cap.mesh = stock
	var a := _pixels()
	cap.mesh = actual
	var b := _pixels()
	cap.mesh = stock
	var aa := _pixels()
	cap.mesh = actual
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
	if count < 18 or peak < 6:
		return false
	if not _capture.is_empty():
		var fmt := Image.FORMAT_RGBA8 if stride == 4 else Image.FORMAT_RGB8
		var out := _capture.path_join("player-cap-wash-" + group)
		if Image.create_from_data(VIEW.x, VIEW.y, false, fmt, a).save_png(out + "-before.png") != OK \
				or Image.create_from_data(VIEW.x, VIEW.y, false, fmt, b).save_png(out + "-after.png") != OK:
			return false
	witness.append_array([count, 0, peak])
	print("GSA_OTA_PLAYER_CAP_WASH_RASTER ", JSON.stringify(witness))
	return true


func _pixels() -> PackedByteArray:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image.get_data() if image != null and image.get_size() == VIEW else PackedByteArray()

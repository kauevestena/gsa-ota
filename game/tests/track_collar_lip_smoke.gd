extends "res://tests/track_arm_swing_smoke.gd"
## Compare the fitted collar while the real track-jacket resident moves.
const Human = preload("res://street/street_human.gd")
const Face = preload("res://street/street_face.gd")
const ROUTES := [
	[[KEY_D, 445], [KEY_W, 520], [0, 900], [KEY_A, 82], [KEY_S, 90], [0, 1500]],
	[[KEY_D, 440], [KEY_W, 42], [0, 3900]],
]
var _evidence_dir := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _raster_attempts := {}
var _hits := {"front": false, "oblique": false}


func _run() -> void:
	root.size = VIEW
	if not _framing and DisplayServer.get_name() == "headless":
		return _fail("The track collar comparison requires a native renderer")
	for route: Array in ROUTES:
		var valid := await _observe_collar(route)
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
			return _fail("The track jacket collar did not match its scoped geometry")
		if _hits.front and _hits.oblique:
			break
	if not _hits.front or not _hits.oblique:
		return _fail("Need visible front and oblique track collar from the ordinary walking camera: " + str(_hits) + "; best attempts: " + str(_raster_attempts))
	print("GSA_OTA_TRACK_COLLAR_LIP_FRAMING_PASS 2" if _framing else "GSA_OTA_TRACK_COLLAR_LIP_NATIVE_PASS 2")
	quit.call_deferred(0)


func _observe_collar(route: Array) -> bool:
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
	var collar := model._body.get_node("StreetCollar") as MeshInstance3D
	if collar == null or model.outfit_id != "track jacket":
		return false
	var camera := root.get_camera_3d()
	var profile: Vector4 = Human.BODY_PROFILES[model.variant % 5 + 1]
	var width := lerpf(0.91, 1.12, inverse_lerp(0.88, 1.26, profile.x))
	var head_profile: Vector4 = Human.HEADS[model.face_id]
	var face_mesh: MeshInstance3D = model._head_pivot.get_node("FaceSkin")
	var rim := Face.neck_rim(face_mesh.mesh)
	var stock_arrays: Array = model._neck_join_surfaces(width, model._head_pivot.position,
		Vector3(head_profile.x, head_profile.y, 1.0), rim, false)[0]
	var stock := ArrayMesh.new()
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock_arrays)
	var live := collar.mesh as ArrayMesh
	if not _scope(stock, live):
		return false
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
			for x: float in [-0.09, 0.09]:
				for y: float in [1.40, 1.50]:
					for z: float in [-0.08, 0.07]:
						var v: Vector3 = collar.to_global(Vector3(x, y, z))
						var p := camera.unproject_position(v)
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
			if crop.size.x < 12.0 or crop.size.y < 8.0 or not root.get_visible_rect().grow(-14.0).encloses(crop):
				continue
			var witness := [tick, label, depth, front, crop.size.x, crop.size.y]
			if _framing:
				print("GSA_OTA_TRACK_COLLAR_LIP_VIEW ", JSON.stringify(witness))
				_hits[label] = true
			else:
				_hits[label] = _compare(collar, stock, live, Rect2i(crop.grow(6.0)), witness, label)
			if _hits.front and _hits.oblique:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if _hits.front and _hits.oblique:
			break
	return collar.mesh == live


func _scope(stock: ArrayMesh, live: ArrayMesh) -> bool:
	var a := stock.surface_get_arrays(0)
	var b := live.surface_get_arrays(0)
	var ai: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if ai.size() != 240 or bi.size() != ai.size():
		return _scope_error("Triangle count changed")
	var max_dip := 0.0
	var changed := 0
	var cap_boundary := {}
	var strip_boundary := {}
	for i in ai.size():
		var old: Vector3 = a[Mesh.ARRAY_VERTEX][ai[i]]
		var next: Vector3 = b[Mesh.ARRAY_VERTEX][bi[i]]
		var n: Vector3 = b[Mesh.ARRAY_NORMAL][bi[i]]
		if not n.is_finite() or n.length() < 0.95 or old.x != next.x or old.z != next.z \
				or a[Mesh.ARRAY_TEX_UV][ai[i]] != b[Mesh.ARRAY_TEX_UV][bi[i]]:
			return _scope_error("Mesh axis, UV or normal changed outside its contract")
		var dip := old.y - next.y
		if dip < -0.0000001 or dip > 0.0151 or (dip > 0.0000001 and (old.z >= 0.0 or old.y < 1.46)):
			return _scope_error("Change escaped the upper front lip")
		if dip > 0.0000001:
			changed += 1
			max_dip = maxf(max_dip,dip)
		if is_equal_approx(old.y,1.493):
			if i < 180:
				strip_boundary[next] = true
			elif i >= 210 and i % 3 != 0:
				cap_boundary[next] = true
	if cap_boundary.size() != 10 or cap_boundary.size() != strip_boundary.size() \
			or not cap_boundary.keys().all(func(x: Vector3) -> bool: return strip_boundary.has(x)):
		return _scope_error("Folded cloth cap is not closed")
	print("GSA_OTA_TRACK_COLLAR_LIP_SCOPE ", JSON.stringify([ai.size()/3, changed, max_dip]))
	return changed > 0 and max_dip >= 0.014

func _scope_error(reason: String) -> bool:
	printerr(reason)
	return false


func _compare(mesh: MeshInstance3D, stock: ArrayMesh, live: ArrayMesh,
		crop: Rect2i, witness: Array, label: String) -> bool:
	mesh.mesh = stock
	var before := _snapshot()
	mesh.mesh = live
	var after := _snapshot()
	mesh.mesh = stock
	var repeat := _snapshot()
	mesh.mesh = live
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
		var best: Array = _raster_attempts.get(label, [])
		if best.is_empty() or outside < best[1] or (outside == best[1] and changed > best[0]):
			_raster_attempts[label] = [changed, outside, peak, witness]
		return false
	if not _evidence_dir.is_empty():
		if before.save_png(_evidence_dir.path_join("track-collar-" + label + "-previous.png")) != OK \
				or after.save_png(_evidence_dir.path_join("track-collar-" + label + "-current.png")) != OK:
			return false
	print("GSA_OTA_TRACK_COLLAR_LIP_RASTER ", JSON.stringify(witness + [changed, outside, peak]))
	return true


func _snapshot() -> Image:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image if image != null and image.get_size() == VIEW else null

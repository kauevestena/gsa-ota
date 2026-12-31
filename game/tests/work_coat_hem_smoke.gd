extends "res://tests/track_arm_swing_smoke.gd"
## Compare the older resident’s lower coat drape from ordinary rear walking views.
const Human = preload("res://street/street_human.gd")
const ROUTES := [
	[[KEY_D, 59], [KEY_W, 320], [0, 220]],
	[[KEY_D, 48], [KEY_W, 430], [0, 220]],
	[[KEY_D, 72], [KEY_W, 500], [0, 220]],
]
var _evidence_dir := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _hits := {"rear": false, "oblique": false}
var _rejection_logged := false



func _run() -> void:
	root.size = VIEW
	if not _framing and DisplayServer.get_name() == "headless":
		return _fail("The coat fold comparison requires a native renderer")
	for route: Array in ROUTES:
		var valid := await _observe_coat(route)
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
			return _fail("The work coat surface did not match the geometry scope")
		if _hits.rear and _hits.oblique:
			break
	if not _hits.rear or not _hits.oblique:
		return _fail("Need visible rear and rear-oblique coat hem from the ordinary walking camera: " + str(_hits))
	print("GSA_OTA_WORK_COAT_HEM_FRAMING_PASS 2" if _framing else "GSA_OTA_WORK_COAT_HEM_NATIVE_PASS 2")
	quit.call_deferred(0)


func _observe_coat(route: Array) -> bool:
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
	var resident := current_scene.get_node("Pedestrians").get_child(0) as Node3D
	var model := resident.get_node("StreetHuman")
	var torso := model.find_child("StreetTorso", true, false) as MeshInstance3D
	if torso == null or model.outfit_id != "work jacket":
		return false
	var camera := root.get_camera_3d()
	var sun: DirectionalLight3D
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sun = child
			break
	if sun == null:
		return false
	var light_ray := -sun.global_basis.z
	if light_ray.y >= -0.01:
		return false
	var live := torso.mesh
	var key: Array = []
	for row in Human._torso_samples:
		if not row[0] and row[1] == 0:
			key = row
			break
	if key.is_empty():
		return false
	# All five unrelated authored torso rows remain byte-identical.
	var previous_hashes := {
		"true:0": "3174d126d97b0d780bddc08fb28660859b8ff84d0a02471c421067b6e61acb62",
		"false:1": "1f1573488a6e840dce6df4e36657b725ff1980b3d0456a124e85e782e4f4f9cf",
		"false:2": "dc01e7bd98528a5f826197a6d27139f10d6ebf02621d492724d2efc20d0299c0",
		"false:3": "2e1574e0f908ee0ed07e6d2377c2ef1e3209346ffe84527bab1dba3e0e603649",
		"false:4": "08cd03a2bf432843dbb19c28c9742be1406d1e8e722fe61b96a87ead7b2b5ab8"
	}
	var checked := 0
	for row in Human._torso_samples:
		var id := str(row[0])+":"+str(row[1])
		if previous_hashes.has(id):
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(var_to_bytes(Human._torso_samples[row]))
			if digest.finish().hex_encode() != previous_hashes[id]:
				return false
			checked += 1
	if checked != 5:
		return false
	print("GSA_OTA_WORK_COAT_HEM_OTHER_TORSOS_PASS 5")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	model._append_profiles(surface, key[2], 12, key[3], 3, Vector3.ZERO, 0.0, PackedFloat32Array(),
		false, true, model._work_collar_relief.bind(false), key[4])
	surface.index()
	var stock_arrays := surface.commit_to_arrays()
	if not _scope(stock_arrays, Human._torso_samples[key]):
		return false
	var stock := ArrayMesh.new()
	stock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stock_arrays)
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
			var rear := resident.global_basis.z.dot(feet.direction_to(camera.global_position))
			if depth < 4.25 or depth > 8.6 or rear < 0.49 or not _readable(walker, camera, feet, head, depth):
				continue
			var label := "rear" if rear >= 0.82 else "oblique"
			if _hits[label]:
				continue
			var crop := Rect2()
			var shadow := Rect2()
			for x: float in [-0.32, 0.32]:
				for y: float in [0.69, 1.11]:
					for z: float in [-0.10, 0.30]:
						var v: Vector3 = model.to_global(Vector3(x, y, z))
						var p := camera.unproject_position(v)
						crop = Rect2(p, Vector2.ONE) if crop == Rect2() else crop.expand(p)
						# A deformed mesh also moves its cast shadow. Bound only the
						# portion of the sun ray between the lower coat and pavement;
						# nearer obstacles can intercept that same projected interval.
						var end := v + light_ray * maxf(0.0, (0.015 - v.y) / light_ray.y)
						var q := camera.unproject_position(end)
						shadow = Rect2(p, Vector2.ONE) if shadow == Rect2() else shadow.expand(p)
						shadow = shadow.expand(q)
			if crop.size.x < 24.0 or crop.size.y < 12.0 or not root.get_visible_rect().grow(-14.0).encloses(crop):
				continue
			var witness := [tick, label, depth, rear, crop.size.x, crop.size.y]
			if _framing:
				print("GSA_OTA_WORK_COAT_HEM_VIEW ", JSON.stringify(witness))
				_hits[label] = true
			else:
				_hits[label] = _compare(torso, stock, live, Rect2i(crop.grow(6.0)), Rect2i(shadow.grow(6.0)), witness, label)
			if _hits.rear and _hits.oblique:
				break
		if leg[0] != 0:
			_key(leg[0], false)
		if _hits.rear and _hits.oblique:
			break
	return torso.mesh == live


func _scope(a: Array, b: Array) -> bool:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(var_to_bytes(a))
	if hash.finish().hex_encode() != "05c3e24d77cd20e72ba2e4cfc0879a3f2fa37716b732df84e5f809ff7e6ed468":
		return false
	for attr in Mesh.ARRAY_MAX:
		if attr != Mesh.ARRAY_VERTEX and attr != Mesh.ARRAY_NORMAL and a[attr] != b[attr]:
			return false
	if a[Mesh.ARRAY_VERTEX].size() != b[Mesh.ARRAY_VERTEX].size():
		return false
	var count := 0
	for i in a[Mesh.ARRAY_VERTEX].size():
		var before: Vector3 = a[Mesh.ARRAY_VERTEX][i]
		var after: Vector3 = b[Mesh.ARRAY_VERTEX][i]
		if before == after:
			continue
		if before.y != after.y or before.y > 0.834 or before.z <= 0.0 or before.distance_to(after) > 0.027:
			return false
		count += 1
	if count != 15:
		return false
	var normals := 0
	for i in a[Mesh.ARRAY_NORMAL].size():
		if a[Mesh.ARRAY_NORMAL][i] != b[Mesh.ARRAY_NORMAL][i]:
			if a[Mesh.ARRAY_VERTEX][i].y > 0.889:
				return false
			normals += 1
	if normals != 15:
		return false
	print("GSA_OTA_WORK_COAT_HEM_SCOPE_PASS 15")
	return true


func _compare(mesh: MeshInstance3D, stock: Mesh, live: Mesh,
		crop: Rect2i, shadow: Rect2i, witness: Array, label: String) -> bool:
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
	var shadow_changes := 0
	var peak := 0
	var channels := a.size() / (VIEW.x * VIEW.y)
	for i in VIEW.x * VIEW.y:
		var off := i * channels
		var delta := maxi(absi(a[off] - b[off]), maxi(absi(a[off + 1] - b[off + 1]), absi(a[off + 2] - b[off + 2])))
		if delta == 0:
			continue
		var pixel := Vector2i(i % VIEW.x, i / VIEW.x)
		if crop.has_point(pixel):
			if delta >= 4:
				changed += 1
			peak = maxi(peak, delta)
		elif shadow.has_point(pixel):
			shadow_changes += 1
		else:
			outside += 1
	if outside > 0 or changed < 8 or peak < 6:
		if label == "oblique" and not _rejection_logged:
			_rejection_logged = true
			print("GSA_OTA_WORK_COAT_HEM_REJECT ", JSON.stringify(witness + [changed, outside, peak, shadow_changes, str(crop), str(shadow)]))
		return false
	if not _evidence_dir.is_empty():
		if before.save_png(_evidence_dir.path_join("work-coat-hem-" + label + "-previous.png")) != OK \
				or after.save_png(_evidence_dir.path_join("work-coat-hem-" + label + "-current.png")) != OK:
			return false
	print("GSA_OTA_WORK_COAT_HEM_RASTER ", JSON.stringify(witness + [changed, outside, peak, shadow_changes]))
	return true


func _snapshot() -> Image:
	RenderingServer.force_draw(true, 0.0)
	var image := root.get_texture().get_image()
	return image if image != null and image.get_size() == VIEW else null

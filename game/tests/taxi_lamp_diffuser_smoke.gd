extends "res://tests/sedan_rear_seal_smoke.gd"
## Same moving taxi, shader, camera and silhouette; compare only the five lamp faces.

class FlatLampReference extends "res://street/street_vehicle_builder.gd":
	func _taxi_lamp() -> void:
		# A low, removable sign on the sedan's original crown. It rides with
		# the existing sprung-shell vertex transform and adds no draw surface.
		var lo := 0.684
		var hi := 0.830
		var front := -0.232
		var rear := -0.040
		var half := 0.315
		var cap := 0.259
		var cream := Color("#ddd1ae")
		var rim := Color("#565242")
		_quad(Vector3(-half, lo, front), Vector3(half, lo, front), Vector3(cap, hi, front + 0.026),
			Vector3(-cap, hi, front + 0.026), cream, Vector3.FORWARD)
		_quad(Vector3(-half, lo, rear), Vector3(half, lo, rear), Vector3(cap, hi, rear - 0.026),
			Vector3(-cap, hi, rear - 0.026), cream.darkened(0.05), Vector3.BACK)
		_quad(Vector3(-cap, hi, front + 0.026), Vector3(cap, hi, front + 0.026),
			Vector3(cap, hi, rear - 0.026), Vector3(-cap, hi, rear - 0.026), cream, Vector3.UP)
		for side: float in [-1.0, 1.0]:
			_quad(Vector3(side * half, lo, front), Vector3(side * half, lo, rear),
				Vector3(side * cap, hi, rear - 0.026), Vector3(side * cap, hi, front + 0.026), rim, Vector3.RIGHT * side)
		for end: float in [-1.0, 1.0]:
			var z := front if end < 0.0 else rear
			var top := z - end * 0.026
			_taxi_glyph(z, top, end)


func _run() -> void:
	const TAXI_PAINT := Color("#a58a4d")
	var key := [Art.Style.SEDAN, TAXI_PAINT, true]
	var before := FlatLampReference.new()._surface_arrays(Art.Style.SEDAN, TAXI_PAINT, true)
	var after := Art.new()._surface_arrays(Art.Style.SEDAN, TAXI_PAINT, true)
	var baked := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if not baked.has(key) or var_to_bytes(baked[key]) != var_to_bytes(after):
		return _fail("The default moving taxi did not load the exact baked lamp")
	var changed := 0
	for attr in Mesh.ARRAY_MAX:
		if attr != Mesh.ARRAY_COLOR:
			if var_to_bytes(after[attr]) != var_to_bytes(before[attr]):
				return _fail("The lamp changed car geometry, normals or UVs")
		else:
			for i in before[Mesh.ARRAY_VERTEX].size():
				if before[attr][i] == after[attr][i]:
					continue
				changed += 1
				var p: Vector3 = before[Mesh.ARRAY_VERTEX][i]
				if p.y < 0.683 or p.y > 0.831 or p.z < -0.233 or p.z > -0.039 or absf(p.x) > 0.316:
					return _fail("The lamp changed paint outside its casing")
	if changed != 28:
		return _fail("The five original lamp faces no longer match their expected vertices")
	print("GSA_OTA_TAXI_LAMP_SCOPE_PASS 28")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The taxi lamp needs a renderer")
	var node := Art._make_mesh_instance(before)
	var stock: ArrayMesh = node.mesh
	node.free()
	var hit := {"shade": false, "sun": false}
	var stats := {"shade": Vector3i.ZERO, "sun": Vector3i.ZERO}
	var close_route := [[KEY_D, 113], [KEY_W, 115], [KEY_D, 30]]
	var broad_route := [[KEY_W, 90], [KEY_D, 230]]
	for route: Array in [close_route, broad_route]:
		if not await _sample_lamp_route(route, stock, after, hit, stats):
			return
		if hit.sun and hit.shade:
			break
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	print("GSA_OTA_TAXI_LAMP_DIAGNOSTICS ", JSON.stringify([
		[stats.shade.x, stats.shade.y, stats.shade.z], [stats.sun.x, stats.sun.y, stats.sun.z]]))
	if not hit.sun or not hit.shade:
		return _fail("The lamp did not read in both normal sun and shade views")
	print("GSA_OTA_TAXI_LAMP_FRAMING_PASS 2" if _census else "GSA_OTA_TAXI_LAMP_NATIVE_PASS 2")
	quit()


func _sample_lamp_route(route: Array, stock: ArrayMesh, after: Array, hit: Dictionary, stats: Dictionary) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		_fail("Title lost keyboard focus")
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var car := current_scene.get_node("TrafficEast") as CharacterBody3D
	var shell := car.get_node("TrafficSedan") as MeshInstance3D
	var cam := root.get_camera_3d()
	var sun := Vector3.ZERO
	for child in current_scene.get_children():
		if child is DirectionalLight3D and child.shadow_enabled:
			sun = child.global_basis.z
			break
	if sun == Vector3.ZERO:
		_fail("Street directional light is missing")
		return false
	var live: ArrayMesh = shell.mesh
	var candidate := Art._make_mesh_instance(after)
	var live_exact := var_to_bytes(live.surface_get_arrays(0)) == var_to_bytes(candidate.mesh.surface_get_arrays(0))
	candidate.free()
	if not live_exact:
		_fail("The ordinary route is not using the production lamp")
		return false
	RenderingServer.render_loop_enabled = false
	for leg: Array in route:
		_key(leg[0], true)
		for i in leg[1]:
			await physics_frame
		_key(leg[0], false)
	var prior := car.global_position
	for i in 420:
		await physics_frame
		var speed := prior.distance_to(car.global_position) * 60.0
		prior = car.global_position
		if cam != root.get_camera_3d() or not actor.is_on_floor():
			RenderingServer.render_loop_enabled = true
			_fail("The camera or moving taxi left the ordinary Street route")
			return false
		var point := car.to_global(_posed_body(Vector3(0.0, 0.758, -0.134), shell))
		var view := point.direction_to(cam.global_position)
		var dist := cam.global_position.distance_to(point)
		if dist < 5.0 or dist > 11.0 or absf(view.dot(car.global_basis.z)) < 0.38 \
				or not _visible(point + 0.02 * Vector3.UP, cam.global_position, car, actor):
			continue
		var lit := _visible(point + 0.075 * Vector3.UP, point + sun * 45.0, car, actor)
		var group := "sun" if lit else "shade"
		if hit[group] or speed < 0.25:
			continue
		var rect := Rect2()
		for x: float in [-0.316, 0.316]:
			for y: float in [0.683, 0.831]:
				for z: float in [-0.235, -0.036]:
					var world := car.to_global(_posed_body(Vector3(x, y, z), shell))
					var pix := cam.unproject_position(world)
					rect = Rect2(pix, Vector2.ONE) if rect == Rect2() else rect.expand(pix)
		if rect.size.x < 19.0 or rect.size.y < 5.0 or not Rect2(Vector2.ZERO, VIEW).grow(-20).encloses(rect):
			continue
		var score: Vector3i = stats[group]
		score.x += 1
		stats[group] = score
		if _census:
			print("GSA_OTA_TAXI_LAMP_FRAME ", JSON.stringify([route, group, i, dist, str(rect)]))
			hit[group] = true
			continue
		shell.mesh = stock
		var a := _pixels()
		shell.mesh = live
		var b := _pixels()
		shell.mesh = stock
		var aa := _pixels()
		shell.mesh = live
		if a.is_empty() or a.size() != b.size() or a != aa:
			RenderingServer.render_loop_enabled = true
			_fail("The same moving route frame did not compare exactly")
			return false
		var evidence := _scan(a, b, Rect2i(rect.grow(6)))
		if evidence.y != 0:
			RenderingServer.render_loop_enabled = true
			_fail("The lamp changed visible pixels outside the trim")
			return false
		stats[group] = Vector3i(score.x, maxi(score.y, evidence.x), maxi(score.z, evidence.z))
		if evidence.x >= 12 and evidence.z >= 18:
			print("GSA_OTA_TAXI_LAMP_RGB ", JSON.stringify([group, i, dist, evidence.x, evidence.z]))
			hit[group] = true
		if hit.sun and hit.shade:
			break
	RenderingServer.render_loop_enabled = true
	return true

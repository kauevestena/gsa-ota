extends "res://tests/sedan_rear_seal_smoke.gd"
## Exercise identical production traffic through the title's normal starting camera.

const MOUTH := Vector3(0.0, -0.104, 1.843)
const STOCK_PAINT := Color("#815c50")

class StockShell extends "res://street/street_vehicle_builder.gd":
	func _compact_bumper_reflectors() -> void:
		pass


func _run() -> void:
	var key := [Art.Style.HATCHBACK, STOCK_PAINT, false]
	var before: Array = StockShell.new()._surface_arrays(Art.Style.HATCHBACK, STOCK_PAINT)
	var after: Array = Art.new()._surface_arrays(Art.Style.HATCHBACK, STOCK_PAINT)
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if not bank.has(key) or var_to_bytes(bank[key]) != var_to_bytes(after):
		return _fail("The moving compact does not load the exact baked reflectors")
	if after[Mesh.ARRAY_INDEX].size() - before[Mesh.ARRAY_INDEX].size() != 12:
		return _fail("The bumper inserts must add exactly four opaque triangles")
	var touched := 0
	# Index() may merge repeated vertices. Validate old attributes by
	# expanding the original and new triangle lists before comparing.
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
		var lhs: Variant = before[slot]
		var rhs: Variant = after[slot]
		var cut: int = before[Mesh.ARRAY_INDEX].size() - 90
		for i in before[Mesh.ARRAY_INDEX].size():
			var a: Variant = lhs[before[Mesh.ARRAY_INDEX][i]]
			var next: int = i if i < cut else i + 12
			var b: Variant = rhs[after[Mesh.ARRAY_INDEX][next]]
			if a != b:
				return _fail("Existing compact vertices, normals or finish changed")
		if slot == Mesh.ARRAY_VERTEX:
			for i in range(cut, cut + 12):
				var v: Vector3 = rhs[after[Mesh.ARRAY_INDEX][i]]
				if absf(v.x) < 0.40 or absf(v.x) > 0.54 or v.y < -0.127 or v.y > -0.081 or v.z < 1.838 or v.z > 1.845:
					return _fail("A passive insert left the original compact's rear bumper")
				touched += 1
	if touched != 12:
		return _fail("Missing passive insert corners")
	for variant in bank:
		if variant != key:
			if var_to_bytes(bank[variant]) != var_to_bytes(StockShell.new()._surface_arrays(variant[0], variant[1], variant[2])):
				return _fail("Another fleet variant changed")
	var old := Art._make_mesh_instance(before)
	var stock: ArrayMesh = old.mesh
	old.free()
	var update := Art._make_mesh_instance(after)
	var wanted: ArrayMesh = update.mesh
	update.free()
	if stock.get_aabb() != wanted.get_aabb() or stock.get_surface_count() != wanted.get_surface_count():
		return _fail("The bumper inserts changed fleet bounds or draw surfaces")
	print("GSA_OTA_COMPACT_REFLECTORS_SCOPE_PASS 4")
	if _scope_only:
		quit(0)
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The reflector comparison needs rendered gameplay")
	var accepted := await _capture_reflectors(stock, wanted)
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not accepted:
		return _fail("Need both sun and shade reflector witnesses on the stock route")
	print("GSA_OTA_COMPACT_REFLECTORS_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_REFLECTORS_NATIVE_PASS 2")
	quit(0)


func _capture_reflectors(stock: ArrayMesh, wanted: ArrayMesh) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var car := current_scene.get_node("TrafficWest") as CharacterBody3D
	var shell := car.get_node("TrafficHatchback") as MeshInstance3D
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	if var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(wanted.surface_get_arrays(0)):
		return false
	var sun := Vector3.ZERO
	for lamp in current_scene.get_children():
		if lamp is DirectionalLight3D and lamp.shadow_enabled:
			sun = lamp.global_basis.z
			break
	if sun == Vector3.ZERO:
		return false
	RenderingServer.render_loop_enabled = false
	var last := car.global_position
	var hit := {"sun": false, "shade": false}
	var considered := {"sun": 0, "shade": 0}
	for tick in 2200:
		await physics_frame
		var speed := last.distance_to(car.global_position) * 60.0
		last = car.global_position
		if speed < 0.25 or not actor.is_on_floor() or root.get_camera_3d() != camera:
			continue
		var outward := car.global_basis.z
		var point := shell.to_global(_posed_body(MOUTH, shell))
		var dist := point.distance_to(camera.global_position)
		if dist < 5.0 or dist > 12.0 or point.direction_to(camera.global_position).dot(outward) < 0.38:
			continue
		if not _visible(point + outward * 0.02, camera.global_position, car, actor):
			continue
		var rect := Rect2()
		for x: float in [-0.54, 0.54]:
			for y: float in [-0.023, 0.023]:
				for z: float in [-0.006, 0.003]:
					var p := shell.to_global(_posed_body(MOUTH + Vector3(x, y, z), shell))
					if camera.is_position_behind(p):
						return false
					var screen := camera.unproject_position(p)
					rect = Rect2(screen, Vector2.ONE) if rect == Rect2() else rect.expand(screen)
		if rect.size.x < 38.0 or rect.size.y < 3.0 or not Rect2(Vector2.ZERO, VIEW).grow(-21.0).encloses(rect):
			continue
		var cosine := outward.dot(sun)
		if cosine <= 0.16:
			continue
		var lit := _visible(point + outward * 0.02, point + sun * 45.0, car, actor)
		var group := "sun" if lit else "shade"
		if hit[group]:
			continue
		considered[group] += 1
		if _census:
			print("GSA_OTA_COMPACT_REFLECTORS_FRAME ", JSON.stringify([tick, group, dist, cosine, lit, str(rect)]))
			hit[group] = true
		else:
			shell.mesh = stock
			var a := _pixels()
			shell.mesh = live
			var b := _pixels()
			shell.mesh = stock
			var aa := _pixels()
			shell.mesh = live
			if a.is_empty() or a.size() != b.size() or a != aa:
				printerr("Stock comparison did not repeat in the same camera")
				return false
			var diff := _scan(a, b, Rect2i(rect.grow(6.0)))
			if diff.y != 0:
				printerr("Pixels changed outside the reflector crop")
				return false
			if diff.x >= 20 and diff.z >= 16:
				print("GSA_OTA_COMPACT_REFLECTORS_RGB ", JSON.stringify([tick, group, dist, cosine, lit, diff.x, diff.z]))
				hit[group] = true
		if hit.sun and hit.shade:
			break
	print("GSA_OTA_COMPACT_REFLECTORS_CONSIDERED ", JSON.stringify(considered))
	return hit.sun and hit.shade

extends "res://tests/sedan_rear_seal_smoke.gd"
## Exercise identical production traffic through the title's normal starting camera.

const MOUTH := Vector3(0.0, 0.052, -1.948)
const STOCK_PAINT := Color("#a58a4d")

class StockShell extends "res://street/street_vehicle_builder.gd":
	func _sedan_grille_louvers() -> void:
		pass


func _run() -> void:
	var key := [Art.Style.SEDAN, STOCK_PAINT, true]
	var before: Array = StockShell.new()._surface_arrays(Art.Style.SEDAN, STOCK_PAINT, true)
	var after: Array = Art.new()._surface_arrays(Art.Style.SEDAN, STOCK_PAINT, true)
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if not bank.has(key) or var_to_bytes(bank[key]) != var_to_bytes(after):
		return _fail("The moving taxi does not load the exact baked louvers")
	var sedan_before: Array = StockShell.new()._surface_arrays(Art.Style.SEDAN, STOCK_PAINT, false)
	var sedan_after: Array = Art.new()._surface_arrays(Art.Style.SEDAN, STOCK_PAINT, false)
	if after[Mesh.ARRAY_INDEX].size() - before[Mesh.ARRAY_INDEX].size() != 36 or \
			sedan_after[Mesh.ARRAY_INDEX].size() - sedan_before[Mesh.ARRAY_INDEX].size() != 36:
		return _fail("The grille must add exactly 12 opaque triangles to each sedan")
	for slot in Mesh.ARRAY_MAX:
		if sedan_before[slot] == null:
			if sedan_after[slot] != null:
				return _fail("The grille added a new attribute channel")
		elif var_to_bytes(sedan_after[slot].slice(0, sedan_before[slot].size())) != var_to_bytes(sedan_before[slot]):
			return _fail("The grille changed the stock sedan array prefix")
	for i in range(sedan_before[Mesh.ARRAY_VERTEX].size(), sedan_after[Mesh.ARRAY_VERTEX].size()):
		var v: Vector3 = sedan_after[Mesh.ARRAY_VERTEX][i]
		if absf(v.x) > 0.206 or v.y < 0.023 or v.y > 0.083 or v.z < -1.949 or v.z > -1.938:
			return _fail("The slats changed geometry outside the stock radiator mouth")
	for variant in bank:
		if variant[0] != Art.Style.SEDAN:
			if var_to_bytes(bank[variant]) != var_to_bytes(StockShell.new()._surface_arrays(variant[0], variant[1], variant[2])):
				return _fail("Another fleet body changed")
	var old := Art._make_mesh_instance(before)
	var stock: ArrayMesh = old.mesh
	old.free()
	var update := Art._make_mesh_instance(after)
	var wanted: ArrayMesh = update.mesh
	update.free()
	if stock.get_aabb() != wanted.get_aabb() or stock.get_surface_count() != wanted.get_surface_count():
		return _fail("The louvers changed fleet bounds or draw surfaces")
	print("GSA_OTA_SEDAN_GRILLE_LOUVERS_SCOPE_PASS 12")
	if _scope_only:
		quit(0)
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("The grille comparison needs rendered gameplay")
	var accepted := await _capture_grille(stock, wanted)
	RenderingServer.render_loop_enabled = true
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	if not accepted:
		return _fail("Need both sun and shade grille witnesses on the stock route")
	print("GSA_OTA_SEDAN_GRILLE_LOUVERS_FRAMING_PASS 2" if _census else "GSA_OTA_SEDAN_GRILLE_LOUVERS_NATIVE_PASS 2")
	quit(0)


func _capture_grille(stock: ArrayMesh, wanted: ArrayMesh) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return false
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await scene_changed
	var car := current_scene.get_node("TrafficEast") as CharacterBody3D
	var shell := car.get_node("TrafficSedan") as MeshInstance3D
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
	# Walk east, then north, without moving the camera or staging traffic.
	_key(KEY_D, true)
	for step in 526:
		await physics_frame
	_key(KEY_D, false)
	_key(KEY_W, true)
	for step in 65:
		await physics_frame
	_key(KEY_W, false)
	var last := car.global_position
	var hit := {"sun": false, "shade": false}
	var considered := {"sun": 0, "shade": 0}
	for tick in 3200:
		await physics_frame
		var speed := last.distance_to(car.global_position) * 60.0
		last = car.global_position
		if speed < 0.25 or not actor.is_on_floor() or root.get_camera_3d() != camera:
			continue
		var outward := -car.global_basis.z
		var point := shell.to_global(_posed_body(MOUTH, shell))
		var dist := point.distance_to(camera.global_position)
		if dist < 5.0 or dist > 10.0 or point.direction_to(camera.global_position).dot(outward) < 0.38:
			continue
		if not _visible(point + outward * 0.02, camera.global_position, car, actor):
			continue
		var rect := Rect2()
		for x: float in [-0.208, 0.208]:
			for y: float in [-0.032, 0.035]:
				for z: float in [-0.002, 0.011]:
					var p := shell.to_global(_posed_body(MOUTH + Vector3(x, y, z), shell))
					if camera.is_position_behind(p):
						return false
					var screen := camera.unproject_position(p)
					rect = Rect2(screen, Vector2.ONE) if rect == Rect2() else rect.expand(screen)
		if rect.size.x < 22.0 or rect.size.y < 4.4 or not Rect2(Vector2.ZERO, VIEW).grow(-21.0).encloses(rect):
			continue
		# Require the grille to face the sun in both samples. A low
		# cosine alone does not prove the shaded car entered a shadow.
		var facing_sun := outward.dot(sun)
		if facing_sun <= 0.16:
			continue
		var lit := _visible(point + outward * 0.02, point + sun * 45.0, car, actor)
		var group := "sun" if lit else "shade"
		if hit[group]:
			continue
		considered[group] += 1
		if _census:
			print("GSA_OTA_SEDAN_GRILLE_LOUVERS_FRAME ", JSON.stringify([tick, group, dist, facing_sun, lit, str(rect)]))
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
				printerr("Pixels changed outside the grille crop")
				return false
			if diff.x >= 20 and diff.z >= 16:
				print("GSA_OTA_SEDAN_GRILLE_LOUVERS_RGB ", JSON.stringify([tick, group, dist, facing_sun, lit, diff.x, diff.z]))
				hit[group] = true
		if hit.sun and hit.shade:
			break
	print("GSA_OTA_SEDAN_GRILLE_LOUVERS_CONSIDERED ", JSON.stringify(considered))
	return hit.sun and hit.shade

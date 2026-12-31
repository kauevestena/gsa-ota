extends "res://tests/sedan_rear_seal_smoke.gd"
const STOCK_PAINT := Color("#815c50")

var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _native_diagnostics := {}
var _best_raster := {}
const SOUTH := [[KEY_S, 90], [KEY_NONE, 2280], [KEY_D, 125], [KEY_NONE, 2280], [KEY_D, 186], [KEY_NONE, 2280]]

class Stock extends "res://street/street_vehicle_builder.gd":
	func _compact_front_wipers(_sill: Vector3, _header: Vector3) -> void:
		pass


func _run() -> void:
	var key := [Art.Style.HATCHBACK, STOCK_PAINT, false]
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5 or not bank.has(key):
		return _fail("Five exact baked fleet surfaces required")
	var stock_mesh: ArrayMesh
	for k: Array in bank:
		var expected: Array = Art.new()._surface_arrays(k[0], k[1], k[2])
		if var_to_bytes(expected) != var_to_bytes(bank[k]):
			return _fail("A baked surface differs from its source geometry")
		var old: Array = Stock.new()._surface_arrays(k[0], k[1], k[2])
		if k == key:
			if not _unchanged_except_wipers(old, expected):
				return _fail("The compact blades moved a stock triangle or crossed the existing rim")
			var scratch := Art._make_mesh_instance(old)
			stock_mesh = scratch.mesh
			scratch.free()
		elif var_to_bytes(old) != var_to_bytes(expected):
			return _fail("A noncompact vehicle changed")
	print("GSA_OTA_COMPACT_FRONT_WIPERS_SCOPE_PASS 12")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native witness requires a renderer")
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Original keyboard entry disabled")
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var car := current_scene.get_node("TrafficWest") as CharacterBody3D
	var shell := car.get_node("TrafficHatchback") as MeshInstance3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	var expected_node := Art._make_mesh_instance(bank[key])
	var expected := expected_node.mesh as ArrayMesh
	expected_node.free()
	if stock_mesh == null or live == null or live.get_aabb() != stock_mesh.get_aabb() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(expected.surface_get_arrays(0)):
		return _fail("The live traffic shell must match the exact baked candidate")
	var collision: Array = _shape_signature(car)
	if collision.size() != 1 or collision[0][4] != Vector3(1.73, 1.24, 3.82):
		return _fail("Street traffic must retain its stock box collision shape")
	var sun := Vector3.ZERO
	for lamp in current_scene.get_children():
		if lamp is DirectionalLight3D and lamp.shadow_enabled: sun = lamp.global_basis.z
	var last := car.global_position
	var found := {}
	var hit := {"sun": false, "shade": false}
	var tick := 0
	RenderingServer.render_loop_enabled = false
	for command: Array in SOUTH:
		if hit.sun and hit.shade:
			break
		if command[0] != KEY_NONE: _key(command[0],true)
		for _i in command[1]:
			await physics_frame
			tick += 1
			var moved := car.global_position.distance_to(last)
			last = car.global_position
			if tick % 3 or moved * 60.0 < .5 or not actor.is_on_floor(): continue
			var eye := car.to_local(camera.global_position)
			if eye.z > -2.0 or absf(eye.x) < 0.55:
				continue
			var side := signf(eye.x)
			var out := car.global_basis * Vector3(0.0, 0.67, -0.74).normalized()
			var subject := Vector3(0.0, 0.381, -0.990)
			var center := car.to_global(_posed_body(subject, shell))
			var d := camera.global_position.distance_to(center)
			if d < 4.0 or d > 11.0 or out.dot(center.direction_to(camera.global_position)) < 0.095: continue
			if out.dot(sun) <= 0.16 or not _visible(center + out * 0.025, camera.global_position, car, actor): continue
			var light := "sun" if _visible(center + out * 0.025, center + sun * 44.0, car, actor) else "shade"
			var view := Rect2()
			var xs: Array = [-0.530, 0.488]
			var ys: Array = [0.313, 0.438]
			var zs: Array = [-1.049, -0.939]
			for x: float in xs:
				for y: float in ys:
					for z: float in zs:
						var world := car.to_global(_posed_body(Vector3(x, y, z), shell))
						if camera.is_position_behind(world): continue
						var projected := camera.unproject_position(world)
						view = Rect2(projected, Vector2.ONE) if view == Rect2() else view.expand(projected)
			if not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(view) or view.size.x < 18 or view.size.y < 7:
				continue
			var score := view.size.x * view.size.y
			if not found.has(light) or found[light][0] < score:
				found[light] = [score, tick, side, d, view.size.x, view.size.y, out.dot(sun)]
			if not _census and not hit[light]:
				hit[light] = _native(shell, stock_mesh, live, Rect2i(view.grow(4.0)),
					[tick, light, side, d, view.size.x, view.size.y, out.dot(sun)])
			if hit.sun and hit.shade:
				break
		if command[0] != KEY_NONE: _key(command[0],false)
	RenderingServer.render_loop_enabled = true
	if _shape_signature(car) != collision:
		return _fail("The comparative route changed the live traffic collision shapes")
	print("GSA_OTA_COMPACT_FRONT_WIPERS_FRAMING ", JSON.stringify(found))
	if _census:
		if found.size() != 2:
			return _fail("Need genuine sunlight and shade from paired normal routes")
	else:
		print("GSA_OTA_COMPACT_FRONT_WIPERS_DIAGNOSTICS ", JSON.stringify(_native_diagnostics))
		print("GSA_OTA_COMPACT_FRONT_WIPERS_BEST_RASTER ", JSON.stringify(_best_raster))
		if not hit.sun or not hit.shade:
			return _fail("Need both native before/after frames with stable A/A")
		var audio := actor._footsteps as AudioStreamPlayer3D
		var deadline := Time.get_ticks_msec() + 800
		while audio.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if audio.playing:
			return _fail("Final footstep did not finish")
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
	print("GSA_OTA_COMPACT_FRONT_WIPERS_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_FRONT_WIPERS_NATIVE_PASS 2")
	quit()


func _native(shell: MeshInstance3D, stock: ArrayMesh, live: ArrayMesh, crop: Rect2i, witness: Array) -> bool:
	shell.mesh = stock
	var a := _pixels()
	shell.mesh = live
	var b := _pixels()
	shell.mesh = stock
	var aa := _pixels()
	shell.mesh = live
	var light: String = witness[1]
	if not _native_diagnostics.has(light):
		_native_diagnostics[light] = [0,0,0,0,0]
	var stats: Array = _native_diagnostics[light]
	stats[0] += 1
	if a.is_empty() or a.size() != b.size() or a.size() != aa.size():
		stats[1] += 1
		return false
	if a != aa:
		stats[2] += 1
		return false
	var change := _scan(a, b, crop)
	var rank := change.x if change.y == 0 else -change.y
	if not _best_raster.has(light) or rank > _best_raster[light][0]:
		_best_raster[light] = [rank, witness, str(change), str(crop)]
	if change.y != 0:
		stats[3] += 1
	if change.x < 12 or change.z < 5:
		stats[4] += 1
	if change.x < 12 or change.y != 0 or change.z < 5:
		return false
	if not _out.is_empty():
		var stride := a.size() / (VIEW.x * VIEW.y)
		var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
		var name := _out.path_join("compact-front-wipers-" + str(witness[1]))
		if Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(name + "-before.png") != OK 				or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(name + "-after.png") != OK:
			return false
	witness.append_array([change.x, change.y, change.z])
	print("GSA_OTA_COMPACT_FRONT_WIPERS_RASTER ", JSON.stringify(witness))
	return true


func signatures(arr: Array) -> Dictionary:
	var result := {}
	var triangles: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for j in range(0, triangles.size(), 3):
		var values := []
		for k in 3:
			var i := triangles[j+k]
			values.append([arr[Mesh.ARRAY_VERTEX][i], arr[Mesh.ARRAY_NORMAL][i], arr[Mesh.ARRAY_COLOR][i],
				arr[Mesh.ARRAY_TEX_UV][i], arr[Mesh.ARRAY_TEX_UV2][i]])
		var key := var_to_bytes(values).hex_encode()
		if result.has(key):
			result[key][1] += 1
		else:
			result[key] = [values, 1]
	return result

func bounds(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	return box

func _unchanged_except_wipers(a: Array, b: Array) -> bool:
	if not (bounds(a[Mesh.ARRAY_VERTEX]) == bounds(b[Mesh.ARRAY_VERTEX])): return false
	if not (b[Mesh.ARRAY_INDEX].size() - a[Mesh.ARRAY_INDEX].size() == 36): return false
	var stock := signatures(a)
	var candidate := signatures(b)
	for id in stock:
		if not (candidate.has(id) and stock[id][1] == candidate[id][1]): return false
	var left := 0
	var right := 0
	for id in candidate:
		if stock.has(id):
			continue
		if not (candidate[id][1] == 1): return false
		var pl: Array = candidate[id][0]
		var side := signf(pl[0][0].x)
		if side < 0:
			left += 1
		else:
			right += 1
		for row: Array in pl:
			var p: Vector3 = row[0]
			var v := (p.y - 0.270) / (0.739 - 0.270)
			var z := lerpf(-1.08, -0.66, v)
			var half_width := lerpf(0.734, 0.630, v) * (1.0 - 2.0 * 0.087)
			if not (p.y > 0.305 and p.y < 0.445 and signf(p.x) == side and absf(p.x) < half_width): return false
			if not (z - p.z >= 0.0059 and z - p.z <= 0.0121): return false
			if not (row[1].dot(Vector3(0.0, 0.42, -0.469).normalized()) > 0.999): return false
	if not (left == 6 and right == 6): return false
	return true


func _shape_signature(car: Node3D) -> Array:
	var result: Array = []
	for node: CollisionShape3D in car.find_children("*", "CollisionShape3D", true, false):
		if node.shape is BoxShape3D:
			result.append([node.get_instance_id(), node.shape.get_instance_id(), node.transform,
				node.disabled, node.shape.size])
	return result

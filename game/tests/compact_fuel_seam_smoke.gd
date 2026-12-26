extends "res://tests/sedan_rear_seal_smoke.gd"
const STOCK_PAINT := Color("#815c50")
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _native_diagnostics := {}
var _best_raster := {}
const SOUTH := [[KEY_S, 90], [KEY_NONE, 2280], [KEY_D, 125], [KEY_NONE, 2280], [KEY_D, 186], [KEY_NONE, 2280]]

class Stock extends "res://street/street_vehicle_builder.gd":
	func _compact_filler_seam(_panel: Array[Vector3]) -> void:
		pass


func _run() -> void:
	var key := [Art.Style.HATCHBACK, STOCK_PAINT, false]
	var bank := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if bank.size() != 5 or not bank.has(key):
		return _fail("Asset packet did not load")
	var stock_mesh: ArrayMesh
	for k: Array in bank:
		var stock: Array = Stock.new()._surface_arrays(k[0], k[1], k[2])
		var actual: Array = bank[k]
		if var_to_bytes(actual) != var_to_bytes(Art.new()._surface_arrays(k[0], k[1], k[2])):
			return _fail("One exported bank surface changed relative to its authoring data")
		if k == key:
			if not _scope_flap(stock, actual):
				return _fail("Compact filler seam changed outside its scoped triangles")
			var temp := Art._make_mesh_instance(stock)
			stock_mesh = temp.mesh
			temp.free()
		elif var_to_bytes(stock) != var_to_bytes(actual):
			return _fail("A noncompact vehicle changed")
	if _scope_only:
		quit()
		return
	if DisplayServer.get_name() == "headless" and not _census:
		return _fail("Native witness requires a renderer")
	var accepted := await _observe_route(stock_mesh, bank[key])
	stock_mesh = null
	bank.clear()
	# Do not destroy the Street scene from an observation coroutine or while
	# a fixed-rate simulation has outstanding real-time audio playback.
	RenderingServer.render_loop_enabled = true
	if accepted:
		accepted = await _finish_mix()
	unload_current_scene()
	for i in 4:
		await process_frame
	if not _census:
		await RenderingServer.frame_post_draw
		await process_frame
	if not accepted:
		return _fail("Compact fuel seam route or teardown failed")
	print("GSA_OTA_COMPACT_FUEL_SEAM_FRAMING_PASS 2" if _census else "GSA_OTA_COMPACT_FUEL_SEAM_NATIVE_PASS 2")
	quit.call_deferred(0)


func _finish_mix() -> bool:
	var actor := current_scene.get_node("Walker")
	var audio := actor._footsteps as AudioStreamPlayer3D
	if audio == null and not _census:
		printerr("Walker footsteps did not initialize")
		return false
	var deadline := Time.get_ticks_msec() + 800
	while audio != null and audio.playing and Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame
	if audio != null and audio.playing:
		printerr("Final footstep did not finish")
		return false
	var grace_ms := maxi(40, ceili(AudioServer.get_output_latency() * 2000.0))
	var idle_until := Time.get_ticks_msec() + grace_ms
	while Time.get_ticks_msec() < idle_until:
		OS.delay_msec(4)
		await process_frame
	return true


func _observe_route(stock_mesh: ArrayMesh, expected_arrays: Array) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not current_scene.get_node("Center/Content/Street").has_focus():
		printerr("Original keyboard entry disabled")
		return false
	_key(KEY_ENTER,true)
	await process_frame
	_key(KEY_ENTER,false)
	await scene_changed
	var actor := current_scene.get_node("Walker") as CharacterBody3D
	var car := current_scene.get_node("TrafficWest") as CharacterBody3D
	var shell := car.get_node("TrafficHatchback") as MeshInstance3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	var expected_node := Art._make_mesh_instance(expected_arrays)
	var expected := expected_node.mesh as ArrayMesh
	expected_node.free()
	if stock_mesh == null or live == null or live.get_aabb() != stock_mesh.get_aabb() \
			or var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(expected.surface_get_arrays(0)):
		printerr("The live traffic shell must match the exact baked candidate")
		return false
	var collision: Array = _shape_signature(car)
	if collision.size() != 1 or collision[0][4] != Vector3(1.73, 1.24, 3.82):
		printerr("Street traffic must retain its stock box collision shape")
		return false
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
			if car.to_local(camera.global_position).x >= 0.0:
				continue
			var side := -1.0
			var out := -car.global_basis.x
			var center := car.to_global(_posed_body(Vector3(-.817, .195, 1.438), shell))
			var d := camera.global_position.distance_to(center)
			if d < 3.7 or d > 9.0 or out.dot(center.direction_to(camera.global_position)) < .48: continue
			if out.dot(sun) <= .16 or not _visible(center+out*.008,camera.global_position,car,actor): continue
			var light := "sun" if _visible(center+out*.02,center+sun*44.0,car,actor) else "shade"
			var view := Rect2()
			for h in [.136,.258]:
				for z in [1.377,1.498]:
					var x := side * lerpf(.853, .819, inverse_lerp(.11, .262, h))
					var world := car.to_global(_posed_body(Vector3(x,h,z),shell))
					if camera.is_position_behind(world): continue
					var p := camera.unproject_position(world)
					view = Rect2(p,Vector2.ONE) if view==Rect2() else view.expand(p)
			if not Rect2(Vector2.ZERO,VIEW).grow(-25).encloses(view) or view.size.x < 5 or view.size.y < 6:
				continue
			var score := view.size.x*view.size.y
			if not found.has(light) or found[light][0]<score:
				found[light]=[score,tick,side,d,view.size.x,view.size.y,out.dot(sun)]
			if not _census and not hit[light]:
				hit[light] = _native(shell, stock_mesh, live, Rect2i(view.grow(5.0)),
					[tick, light, side, d, view.size.x, view.size.y, out.dot(sun)])
			if hit.sun and hit.shade:
				break
		if command[0] != KEY_NONE: _key(command[0],false)
	RenderingServer.render_loop_enabled = true
	if _shape_signature(car) != collision:
		printerr("The comparative route changed the live traffic collision shapes")
		return false
	print("GSA_OTA_COMPACT_FUEL_SEAM_FRAMING ", JSON.stringify(found))
	if _census:
		if found.size() != 2:
			printerr("Need genuine sunlight and shade from paired normal routes")
			return false
	else:
		print("GSA_OTA_COMPACT_FUEL_SEAM_DIAGNOSTICS ", JSON.stringify(_native_diagnostics))
		print("GSA_OTA_COMPACT_FUEL_SEAM_BEST_RASTER ", JSON.stringify(_best_raster))
		if not hit.sun or not hit.shade:
			printerr("Need both native before/after frames with stable A/A")
			return false
	return true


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
		var name := _out.path_join("compact-fuel-seam-" + str(witness[1]))
		if Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(name + "-before.png") != OK 				or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(name + "-after.png") != OK:
			return false
	witness.append_array([change.x, change.y, change.z])
	print("GSA_OTA_COMPACT_FUEL_SEAM_RASTER ", JSON.stringify(witness))
	return true


func _scope_flap(before: Array, after: Array) -> bool:
	var old := _triangles(before)
	var extra := 0
	for row in _expanded(after):
		var key := var_to_bytes(row)
		if int(old.get(key, 0)) > 0:
			old[key] -= 1
			continue
		extra += 1
		for vertex in row:
			var point: Vector3 = vertex[0]
			if point.x < -0.86 or point.x > -0.77 or point.y < 0.12 or point.y > 0.27 \
					or point.z < 1.37 or point.z > 1.505 or vertex[1].x > -0.68 \
					or vertex[2].a != 1.0 or vertex[4] != Vector2(2.0, 0.0):
				return false
	if extra != 16 or old.values().any(func(count: Variant) -> bool: return count != 0):
		return false
	print("GSA_OTA_COMPACT_FUEL_SEAM_SCOPE_PASS 16")
	return true


func _expanded(arrays: Array) -> Array:
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var triangles: Array = []
	for offset in range(0, ids.size(), 3):
		var row: Array = []
		for corner in range(offset, offset + 3):
			var vertex: Array = []
			for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				vertex.append(arrays[attribute][ids[corner]])
			row.append(vertex)
		triangles.append(row)
	return triangles


func _triangles(arrays: Array) -> Dictionary:
	var counts := {}
	for row in _expanded(arrays):
		var key := var_to_bytes(row)
		counts[key] = int(counts.get(key, 0)) + 1
	return counts


func _shape_signature(car: Node3D) -> Array:
	var result: Array = []
	for node: CollisionShape3D in car.find_children("*", "CollisionShape3D", true, false):
		if node.shape is BoxShape3D:
			result.append([node.get_instance_id(), node.shape.get_instance_id(), node.transform,
				node.disabled, node.shape.size])
	return result

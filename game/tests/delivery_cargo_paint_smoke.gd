extends "res://tests/sedan_rear_seal_smoke.gd"
const Builder = preload("res://street/street_vehicle_builder.gd")
const STOCK_PAINT := Color("#8a9986")
var _out := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _native_diagnostics := {}
var _best_raster := {}
const SOUTH := [[KEY_S, 90], [KEY_NONE, 2280], [KEY_D, 125], [KEY_NONE, 2280], [KEY_D, 186], [KEY_NONE, 2280]]

func _run() -> void:
	var key := [Art.Style.DELIVERY, STOCK_PAINT, false]
	var stock_builder := Builder.new()
	stock_builder.cargo_panel_patination = false
	var original := {key: stock_builder._surface_arrays(key[0],key[1],key[2])}
	var updated := Builder.new()
	var bank := {key: updated._surface_arrays(key[0],key[1],key[2])}
	if not _scope(original[key],bank[key]):
		return _fail("Cargo panel gradient changed unrelated geometry or paint")
	print("GSA_OTA_VAN_CARGO_PAINT_SCOPE_PASS 8 12 1")
	var temp := Art._make_mesh_instance(original[key])
	var stock_mesh := temp.mesh as ArrayMesh
	temp.free()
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
	var car := current_scene.get_node("TrafficDockVan") as CharacterBody3D
	var shell := car.get_node("TrafficDelivery") as MeshInstance3D
	var camera := root.get_camera_3d()
	var live := shell.mesh as ArrayMesh
	var expected_node := Art._make_mesh_instance(bank[key])
	var expected := expected_node.mesh as ArrayMesh
	expected_node.free()
	if stock_mesh == null or live == null or live.get_aabb() != stock_mesh.get_aabb() or \
			var_to_bytes(live.surface_get_arrays(0)) != var_to_bytes(expected.surface_get_arrays(0)):
		return _fail("The actual delivery van must be using the revised paint.")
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
			if absf(eye.x) < 2.0:
				continue
			var side := signf(eye.x)
			var out := car.global_basis.x * side
			var subject := Vector3(side * 0.69, 0.60, 0.98)
			var center := car.to_global(_posed_body(subject, shell))
			var d := camera.global_position.distance_to(center)
			if d < 4.0 or d > 11.0 or out.dot(center.direction_to(camera.global_position)) < 0.50: continue
			if out.dot(sun) <= 0.16 or not _visible(center + out * 0.025, camera.global_position, car, actor): continue
			var light := "sun" if _visible(center + out * 0.025, center + sun * 44.0, car, actor) else "shade"
			var view := Rect2()
			var xs: Array = [side * 0.662, side * 0.696]
			var ys: Array = [0.478, 0.727]
			var zs: Array = [0.370, 1.632]
			for x: float in xs:
				for y: float in ys:
					for z: float in zs:
						var world := car.to_global(_posed_body(Vector3(x, y, z), shell))
						if camera.is_position_behind(world): continue
						var projected := camera.unproject_position(world)
						view = Rect2(projected, Vector2.ONE) if view == Rect2() else view.expand(projected)
			if not Rect2(Vector2.ZERO, VIEW).grow(-25).encloses(view) or view.size.x < 30 or view.size.y < 8:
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
	print("GSA_OTA_VAN_CARGO_PAINT_FRAMING ", JSON.stringify(found))
	if _census:
		if found.size() != 2:
			return _fail("Need genuine sunlight and shade from paired normal routes")
	else:
		print("GSA_OTA_VAN_CARGO_PAINT_DIAGNOSTICS ", JSON.stringify(_native_diagnostics))
		print("GSA_OTA_VAN_CARGO_PAINT_BEST_RASTER ", JSON.stringify(_best_raster))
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
	print("GSA_OTA_VAN_CARGO_PAINT_FRAMING_PASS 2" if _census else "GSA_OTA_VAN_CARGO_PAINT_NATIVE_PASS 2")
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
	if change.x < 40 or change.z < 5:
		stats[4] += 1
	if change.x < 40 or change.y != 0 or change.z < 5:
		return false
	if not _out.is_empty():
		var stride := a.size() / (VIEW.x * VIEW.y)
		var format := Image.FORMAT_RGB8 if stride == 3 else Image.FORMAT_RGBA8
		var name := _out.path_join("van-cargo-paint-" + str(witness[1]))
		if Image.create_from_data(VIEW.x, VIEW.y, false, format, a).save_png(name + "-before.png") != OK 				or Image.create_from_data(VIEW.x, VIEW.y, false, format, b).save_png(name + "-after.png") != OK:
			return false
	witness.append_array([change.x, change.y, change.z])
	print("GSA_OTA_VAN_CARGO_PAINT_RASTER ", JSON.stringify(witness))
	return true


func _shape_signature(car: Node3D) -> Array:
	var result: Array = []
	for node: CollisionShape3D in car.find_children("*", "CollisionShape3D", true, false):
		if node.shape is BoxShape3D:
			result.append([node.get_instance_id(), node.shape.get_instance_id(), node.transform,
				node.disabled, node.shape.size])
	return result

func _scope(a: Array, b: Array) -> bool:
	for field in Mesh.ARRAY_MAX:
		if field != Mesh.ARRAY_COLOR and a[field] != b[field]:
			return false
	var sides := [0, 0]
	var unique := {}
	for i in a[Mesh.ARRAY_VERTEX].size():
		var old: Color = a[Mesh.ARRAY_COLOR][i]
		var current: Color = b[Mesh.ARRAY_COLOR][i]
		if old == current:
			continue
		var p: Vector3 = a[Mesh.ARRAY_VERTEX][i]
		var n: Vector3 = a[Mesh.ARRAY_NORMAL][i]
		if absf(p.x) < 0.55 or absf(n.x) < 0.99 or p.y < 0.46 or p.y > 0.77 or p.z < 0.10 or p.z > 1.68 or old.a != current.a:
			return false
		sides[0 if p.x < 0.0 else 1] += 1
		unique[p] = true
	return sides == [6,6] and unique.size() == 8
